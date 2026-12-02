import Foundation
import Combine
#if os(iOS)
import CoreMotion
#endif

/// Tracks the runner (simulated, manual or from the iPhone pedometer) and keeps the music in sync.
@MainActor
final class RunSession: ObservableObject {
    @Published var mode: SyncMode = .cadence
    @Published var source: InputSource = .simulated {
        didSet { source == .motion ? startMotion() : stopMotion() }
    }
    @Published var cadence: Double = 160
    @Published var heartRate: Double = 128
    @Published var targetPace: Double = 170
    @Published var autoDJ = true
    @Published private(set) var isRunning = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var steps: Double = 0
    @Published private(set) var history: [TempoSample] = []
    @Published private(set) var syncPercent: Double = 0
    @Published private(set) var phaseName = ""
    @Published private(set) var motionStatus: String?
    @Published var activities: [RunSummary] = []

    let music: MusicEngine
    private var playedTracks: [String] = []
    private var timer: AnyCancellable?
    private var cadenceSum = 0.0, cadenceCount = 0.0
    private var syncHits = 0.0, syncTotal = 0.0
    private var sampleClock = 0.0, mismatchTime = 0.0
    #if os(iOS)
    private let pedometer = CMPedometer()
    #endif

    init(music: MusicEngine) {
        self.music = music
        timer = Timer.publish(every: 0.1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
    }

    /// Heart-rate zone used in heart-rate mode: above it the music eases off, below it the music pushes.
    let hrZone: ClosedRange<Double> = 140...160

    /// Tempo nudge from heart rate, at most 6% either way.
    var hrAdjustment: Double {
        if heartRate > hrZone.upperBound { return -min(0.06, (heartRate - hrZone.upperBound) * 0.004) }
        if heartRate < hrZone.lowerBound { return min(0.06, (hrZone.lowerBound - heartRate) * 0.004) }
        return 0
    }

    /// The tempo the music should follow, or nil in free play.
    var target: Double? {
        switch mode {
        case .cadence: cadence
        case .heartRate: cadence * (1 + hrAdjustment)
        case .pace: targetPace
        case .off: nil
        }
    }

    var avgCadence: Double { cadenceCount > 0 ? cadenceSum / cadenceCount : 0 }

    var inSync: Bool {
        guard let target, music.isPlaying, music.current != nil else { return false }
        return abs(music.stepBPM - target) / target < 0.03
    }

    func toggleRun() {
        if isRunning {
            isRunning = false
            phaseName = ""
            music.pause()
            if elapsed >= 5 { activities.insert(summary(), at: 0) }
            return
        }
        playedTracks = []
        elapsed = 0
        steps = 0
        cadenceSum = 0; cadenceCount = 0
        syncHits = 0; syncTotal = 0
        sampleClock = 0; mismatchTime = 0
        history = []
        syncPercent = 0
        if source == .simulated {
            cadence = 150
            heartRate = 112
        }
        isRunning = true
        if !music.isPlaying {
            if autoDJ, let target, let best = music.bestTrack(for: target) {
                music.play(best)
            } else {
                music.play(music.current ?? music.tracks[0])
            }
        }
    }

    private func tick() {
        let dt = 0.1
        if isRunning {
            elapsed += dt
            if source == .simulated { simulate() }
            steps += cadence / 60 * dt
            cadenceSum += cadence
            cadenceCount += 1
        }
        music.follow(target: target)
        guard isRunning else { return }

        if music.isPlaying, let title = music.current?.title, !playedTracks.contains(title) {
            playedTracks.append(title)
        }

        if let target, music.isPlaying, let current = music.current {
            syncTotal += 1
            if inSync { syncHits += 1 }
            syncPercent = syncHits / syncTotal * 100

            // Auto-DJ: if the song needs a big stretch for a few seconds, swap to a better match.
            if autoDJ, let best = music.bestTrack(for: target), best != current,
               music.fit(current, target: target) > 0.12 {
                mismatchTime += dt
                if mismatchTime > 3 {
                    music.play(best)
                    mismatchTime = 0
                }
            } else {
                mismatchTime = 0
            }
        }

        sampleClock += dt
        if sampleClock >= 1 {
            sampleClock = 0
            history.append(TempoSample(time: elapsed, runner: cadence,
                                       music: music.isPlaying && music.current != nil ? music.stepBPM : nil))
            if history.count > 120 { history.removeFirst() }
        }
    }

    #if DEBUG
    /// Runs the session instantly, used to generate screenshots.
    func fastForward(seconds: Double) {
        for _ in 0..<Int(seconds * 10) { tick() }
    }
    #endif

    private func summary() -> RunSummary {
        let now = Date()
        let partOfDay = switch Calendar.current.component(.hour, from: now) {
        case 5..<12: "Morning"
        case 12..<17: "Afternoon"
        case 17..<21: "Evening"
        default: "Night"
        }
        return RunSummary(date: now, title: "\(partOfDay) Groove Run", mode: mode, duration: elapsed,
                          steps: steps, avgCadence: avgCadence, syncPercent: syncPercent,
                          history: history, tracks: playedTracks)
    }

    /// A scripted run: warm-up, steady, tempo, sprint, cool-down, repeating every 110 seconds.
    private func simulate() {
        let t = elapsed.truncatingRemainder(dividingBy: 110)
        let phase: (name: String, cadence: Double, hr: Double) = switch t {
        case ..<15: ("Warm-up", 152, 125)
        case ..<40: ("Steady", 166, 146)
        case ..<65: ("Tempo", 176, 160)
        case ..<80: ("Sprint", 186, 174)
        default: ("Cool-down", 154, 138)
        }
        if phaseName != phase.name { phaseName = phase.name }
        var goal = phase.cadence
        if mode == .pace {
            // The runner gradually locks onto the music's target tempo.
            goal = targetPace + (phase.cadence - targetPace) * max(0, 1 - elapsed / 30)
        }
        cadence += (goal - cadence) * 0.025 + .random(in: -0.4...0.4)
        heartRate += (phase.hr - heartRate) * 0.012 + .random(in: -0.2...0.2)
    }

    private func startMotion() {
        #if os(iOS)
        guard CMPedometer.isCadenceAvailable() else {
            motionStatus = "Cadence isn't available on this device."
            return
        }
        motionStatus = "Waiting for steps…"
        pedometer.startUpdates(from: Date()) { [weak self] data, _ in
            guard let stepsPerSecond = data?.currentCadence?.doubleValue else { return }
            Task { @MainActor in
                self?.cadence = stepsPerSecond * 60
                self?.motionStatus = nil
            }
        }
        #endif
    }

    private func stopMotion() {
        #if os(iOS)
        pedometer.stopUpdates()
        #endif
        motionStatus = nil
    }
}
