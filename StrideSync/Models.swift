import Foundation

enum SyncMode: String, CaseIterable, Identifiable {
    case cadence = "Cadence"
    case heartRate = "Heart Rate"
    case pace = "Target Pace"
    case off = "Free Play"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .cadence: "figure.run"
        case .heartRate: "heart.fill"
        case .pace: "speedometer"
        case .off: "music.note"
        }
    }

    var subtitle: String {
        switch self {
        case .cadence: "The music follows your steps: one beat per footstrike."
        case .heartRate: "The music follows your cadence; your heart rate decides if it speeds up or slows down."
        case .pace: "The music holds your target cadence and pulls you up to it."
        case .off: "Just music, played at its original tempo."
        }
    }
}

enum InputSource: String, CaseIterable, Identifiable {
    case simulated = "Simulated run"
    case manual = "Manual"
    case motion = "iPhone sensors"

    var id: String { rawValue }

    static var available: [InputSource] {
        #if os(iOS)
        allCases
        #else
        [.simulated, .manual]
        #endif
    }
}

struct Track: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var artist: String
    var bpm: Double
    var hue: Double
    /// Built-in tracks are synthesized from a style; imported tracks have none.
    var style: BeatStyle?

    static func == (a: Track, b: Track) -> Bool { a.id == b.id }
}

struct TempoSample: Identifiable {
    let id = UUID()
    let time: Double
    let runner: Double
    let music: Double?
}

struct RunSummary: Identifiable {
    let id = UUID()
    let date: Date
    let title: String
    let mode: SyncMode
    let duration: TimeInterval
    let steps: Double
    let avgCadence: Double
    let syncPercent: Double
    let history: [TempoSample]
    let tracks: [String]
    var kudos = false
}

extension Track {
    static let builtIn: [Track] = [
        Track(title: "Morning Stride", artist: "Groove Mile Studio", bpm: 150, hue: 0.08,
              style: BeatStyle(kick: "x...x...x...x...", snare: "....x.......x...", hat: "..x...x...x...x.",
                               bass: "x..x..x...x..x..", root: 98, progression: [0, -4, 3, -2],
                               minor: true, pad: 0.035, arp: false)),
        Track(title: "Tempo Run", artist: "Groove Mile Studio", bpm: 160, hue: 0.55,
              style: BeatStyle(kick: "x...x...x...x...", snare: "....x.......x...", hat: "x.x.x.x.x.x.x.x.",
                               bass: "x.x...x.x.x...x.", root: 110, progression: [0, 5, -4, -2],
                               minor: true, pad: 0.025, arp: true)),
        Track(title: "Neon Miles", artist: "Groove Mile Studio", bpm: 170, hue: 0.83,
              style: BeatStyle(kick: "x.....x...x.....", snare: "....x.......x..x", hat: "x.xxx.x.x.xxx.x.",
                               bass: "x..x..x.x..x..x.", root: 87.3, progression: [0, 3, -4, -2],
                               minor: true, pad: 0.03, arp: true)),
        Track(title: "Final Kick", artist: "Groove Mile Studio", bpm: 180, hue: 0.0,
              style: BeatStyle(kick: "x.........x.....", snare: "....x.......x...", hat: "x.x.x.x.x.x.x.x.",
                               bass: "x.......x.x.....", root: 103.8, progression: [0, 0, -4, -2],
                               minor: true, pad: 0.02, arp: true)),
        Track(title: "Lo-Fi Lope", artist: "Groove Mile Studio", bpm: 85, hue: 0.33,
              style: BeatStyle(kick: "x......x..x.....", snare: "....x.......x...", hat: "x.x.x.x.x.x.x.x.",
                               bass: "x......x..x.....", root: 92.5, progression: [0, 5, 2, 7],
                               minor: false, pad: 0.045, arp: false)),
        Track(title: "Cooldown Glow", artist: "Groove Mile Studio", bpm: 124, hue: 0.62,
              style: BeatStyle(kick: "x...x...x...x...", snare: "....x.......x...", hat: "..x...x...x...x.",
                               bass: "x...x...x...x.x.", root: 110, progression: [0, 7, 9, 5],
                               minor: false, pad: 0.05, arp: true)),
    ]
}
