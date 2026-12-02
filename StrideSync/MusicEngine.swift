import AVFoundation
import Combine

/// Plays tracks through a time-stretch unit so tempo can follow the runner without changing pitch.
@MainActor
final class MusicEngine: ObservableObject {
    @Published private(set) var tracks: [Track] = Track.builtIn
    @Published private(set) var current: Track?
    @Published private(set) var isPlaying = false
    @Published private(set) var rate: Double = 1
    /// 2 for half-time songs (one beat every two steps), 0.5 for double-time songs.
    @Published private(set) var multiplier: Double = 1

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private var buffers: [UUID: AVAudioPCMBuffer] = [:]
    private var connectedFormat: AVAudioFormat?
    private var scheduled = false
    /// Set when a new track starts so its rate jumps straight to the target instead of easing from the old one.
    private var snapRate = false

    /// The song's actual playing tempo.
    var musicBPM: Double { (current?.bpm ?? 0) * rate }
    /// The tempo in steps per minute the song is driving.
    var stepBPM: Double { musicBPM * multiplier }

    init() {
        engine.attach(player)
        engine.attach(timePitch)
        engine.connect(timePitch, to: engine.mainMixerNode, format: nil)
    }

    func play(_ track: Track) {
        guard let buffer = buffer(for: track) else { return }
        current = track
        snapRate = true
        start(buffer)
    }

    func togglePlay() {
        if isPlaying {
            player.pause()
            isPlaying = false
        } else if scheduled {
            player.play()
            isPlaying = true
        } else {
            play(current ?? tracks[0])
        }
    }

    func pause() {
        guard isPlaying else { return }
        player.pause()
        isPlaying = false
    }

    func skip(_ delta: Int) {
        let index = current.flatMap { tracks.firstIndex(of: $0) } ?? -1
        play(tracks[(index + delta + tracks.count) % tracks.count])
    }

    /// Eases playback rate toward the target tempo; call regularly. `nil` returns to the original tempo.
    func follow(target: Double?) {
        guard let track = current else { return }
        var desired = 1.0
        if let target {
            let m = Self.bestMultiplier(bpm: track.bpm, target: target)
            if m != multiplier { multiplier = m }
            desired = min(max(target / (track.bpm * m), 0.6), 1.6)
        } else if multiplier != 1 {
            multiplier = 1
        }
        let next = snapRate ? desired : rate + (desired - rate) * 0.12
        snapRate = false
        if abs(next - rate) > 0.0001 { rate = next }
        timePitch.rate = Float(rate)
    }

    /// Current position in step-beats, used to pulse the UI in time with the music.
    func beatPosition() -> Double? {
        guard isPlaying, let track = current,
              let nodeTime = player.lastRenderTime,
              let playerTime = player.playerTime(forNodeTime: nodeTime) else { return nil }
        return Double(playerTime.sampleTime) / playerTime.sampleRate * track.bpm / 60 * multiplier
    }

    static func bestMultiplier(bpm: Double, target: Double) -> Double {
        [0.5, 1, 2].min { abs(log(target / (bpm * $0))) < abs(log(target / (bpm * $1))) }!
    }

    /// How far a track would have to be stretched to hit the target (0 = perfect).
    func fit(_ track: Track, target: Double) -> Double {
        abs(log(target / (track.bpm * Self.bestMultiplier(bpm: track.bpm, target: target))))
    }

    func bestTrack(for target: Double) -> Track? {
        tracks.min { fit($0, target: target) < fit($1, target: target) }
    }

    // MARK: Imported music

    @discardableResult
    func addImported(title: String, bpm: Double, buffer: AVAudioPCMBuffer) -> Track {
        let track = Track(title: title, artist: "My Music", bpm: bpm, hue: .random(in: 0...1), style: nil)
        buffers[track.id] = buffer
        tracks.append(track)
        return track
    }

    func preview(_ buffer: AVAudioPCMBuffer) {
        current = nil
        rate = 1
        multiplier = 1
        timePitch.rate = 1
        start(buffer)
    }

    func stopPreview() {
        guard current == nil else { return }
        player.stop()
        scheduled = false
        isPlaying = false
    }

    // MARK: Private

    private func buffer(for track: Track) -> AVAudioPCMBuffer? {
        if let buffer = buffers[track.id] { return buffer }
        guard let style = track.style else { return nil }
        let buffer = BeatSynth.render(style, bpm: track.bpm)
        buffers[track.id] = buffer
        return buffer
    }

    private func start(_ buffer: AVAudioPCMBuffer) {
        player.stop()
        if connectedFormat != buffer.format {
            if engine.isRunning { engine.stop() }
            engine.disconnectNodeOutput(player)
            engine.connect(player, to: timePitch, format: buffer.format)
            connectedFormat = buffer.format
        }
        do {
            #if os(iOS)
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            #endif
            if !engine.isRunning { try engine.start() }
        } catch {
            print("Audio engine failed to start: \(error)")
            return
        }
        player.scheduleBuffer(buffer, at: nil, options: .loops)
        player.play()
        scheduled = true
        isPlaying = true
    }
}
