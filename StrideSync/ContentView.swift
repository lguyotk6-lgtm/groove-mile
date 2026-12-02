import SwiftUI
import Charts

enum Theme {
    static let accent = Color(red: 252 / 255, green: 76 / 255, blue: 2 / 255)
    static let ink = Color(red: 0.14, green: 0.14, blue: 0.16)
    static let muted = Color(red: 0.43, green: 0.43, blue: 0.47)
    static let line = Color(red: 0.87, green: 0.87, blue: 0.91)
    static let background = Color(red: 0.95, green: 0.95, blue: 0.96)
    static let surface = Color.white
    static let good = Color(red: 0.13, green: 0.62, blue: 0.33)
}

extension View {
    /// A flat, full-width white block, separated from its neighbours by the grey background.
    func section() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
    }
}

func clock(_ seconds: TimeInterval) -> String {
    let s = Int(seconds)
    return s >= 3600
        ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}

struct StatLabel: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.6)
            .foregroundStyle(Theme.muted)
    }
}

struct ImportItem: Identifiable {
    let id = UUID()
    let url: URL
}

enum AppTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case record = "Record"
    case music = "Music"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: "house.fill"
        case .record: "record.circle"
        case .music: "music.note.list"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var run: RunSession
    @State private var tab: AppTab = .record
    @State private var showImporter = false
    @State private var importItem: ImportItem?

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Group {
                switch tab {
                case .home: ActivityFeed { tab = .record }
                case .record: RecordView()
                case .music: MusicLibrary { showImporter = true }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            TabBar(selection: $tab)
        }
        .background(Theme.background)
        .foregroundStyle(Theme.ink)
        .preferredColorScheme(.light)
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result { importItem = ImportItem(url: url) }
        }
        .sheet(item: $importItem) { item in ImportSheet(item: item) }
        .onChange(of: run.activities.count) { old, new in
            if new > old { withAnimation { tab = .home } }
        }
        #if DEBUG
        .task { await DemoState.apply(run: run, tab: $tab) }
        #endif
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Image("Logo")
                .resizable()
                .frame(width: 30, height: 30)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(tab == .home ? "Groove Mile" : tab.rawValue)
                .font(.system(size: 22, weight: .heavy))
            Spacer()
            if run.isRunning {
                HStack(spacing: 5) {
                    BeatDot()
                    Text("RECORDING").font(.system(size: 11, weight: .heavy)).tracking(0.6)
                }
                .foregroundStyle(Theme.accent)
            }
            if tab == .music {
                Button { showImporter = true } label: {
                    Image(systemName: "plus").font(.title3.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.accent)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.surface.ignoresSafeArea(edges: .top))
        .overlay(alignment: .bottom) { Theme.line.frame(height: 1) }
    }
}

struct TabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                Button { selection = tab } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon).font(.system(size: 20))
                        Text(tab.rawValue).font(.system(size: 11, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .foregroundStyle(selection == tab ? Theme.accent : Theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 4)
        .background(Theme.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Theme.line.frame(height: 1) }
    }
}

/// A small orange dot that flashes on every beat of the music.
struct BeatDot: View {
    @EnvironmentObject private var music: MusicEngine

    var body: some View {
        TimelineView(.animation) { _ in
            let pulse = music.beatPosition().map { exp(-($0 - floor($0)) * 6) } ?? 0
            Circle()
                .fill(Theme.accent)
                .frame(width: 8, height: 8)
                .scaleEffect(0.7 + 0.8 * pulse)
                .opacity(0.35 + 0.65 * pulse)
        }
        .frame(width: 14, height: 14)
    }
}

// MARK: - Record

struct RecordView: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 8) {
                    ModePicker().section()
                    LiveStats()
                    TempoChart().section()
                    NowPlayingCard().section()
                    SensorSection().section()
                    Color.clear.frame(height: 120)
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            RecordButton().padding(.bottom, 12)
        }
    }
}

struct ModePicker: View {
    @EnvironmentObject private var run: RunSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            StatLabel(text: "Sync music to")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SyncMode.allCases) { mode in
                        let selected = run.mode == mode
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) { run.mode = mode }
                        } label: {
                            Label(mode.rawValue, systemImage: mode.icon)
                                .font(.system(size: 14, weight: .semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(selected ? Theme.accent : Theme.surface))
                                .overlay(Capsule().stroke(selected ? Theme.accent : Theme.line, lineWidth: 1))
                                .foregroundStyle(selected ? Color.white : Theme.ink)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(1)
            }
            Text(run.mode.subtitle)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
    }
}

struct LiveStats: View {
    @EnvironmentObject private var run: RunSession
    @EnvironmentObject private var music: MusicEngine

    private var headline: (label: String, value: Double, unit: String) {
        switch run.mode {
        case .cadence: ("Cadence", run.cadence, "steps / min")
        case .heartRate: ("Heart rate", run.heartRate, "bpm")
        case .pace: ("Target cadence", run.targetPace, "steps / min")
        case .off: ("Music tempo", music.musicBPM, "bpm")
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    StatLabel(text: headline.label)
                    BeatDot()
                }
                Text("\(Int(headline.value.rounded()))")
                    .font(.system(size: 96, weight: .heavy))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text(headline.unit)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                if run.mode == .heartRate {
                    Text(hrStatus)
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(run.hrAdjustment < 0 ? Theme.good : Theme.accent)
                        .padding(.top, 4)
                }
                if run.mode == .pace {
                    Text("You: \(Int(run.cadence.rounded())) spm")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.accent)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)

            Theme.line.frame(height: 1)
            HStack(spacing: 0) {
                cell("Time", clock(run.elapsed))
                Theme.line.frame(width: 1)
                cell("Steps", Int(run.steps).formatted())
            }
            .fixedSize(horizontal: false, vertical: true)
            Theme.line.frame(height: 1)
            HStack(spacing: 0) {
                cell("Song tempo", music.current == nil ? "--" : "\(Int(music.musicBPM.rounded()))")
                Theme.line.frame(width: 1)
                syncCell
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(Theme.surface)
    }

    private var hrStatus: String {
        let zone = "Zone \(Int(run.hrZone.lowerBound))–\(Int(run.hrZone.upperBound))"
        let percent = String(format: "%.0f%%", abs(run.hrAdjustment) * 100)
        if run.hrAdjustment > 0 { return "\(zone) · below: music +\(percent) to push" }
        if run.hrAdjustment < 0 { return "\(zone) · above: music −\(percent) to ease off" }
        return "\(zone) · in zone: music follows your steps"
    }

    private func cell(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            StatLabel(text: label)
            Text(value).font(.system(size: 30, weight: .bold)).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }

    private var syncCell: some View {
        let (status, color): (String, Color) = if run.mode == .off {
            ("Free play", Theme.muted)
        } else if !music.isPlaying {
            ("Music paused", Theme.muted)
        } else if run.inSync {
            ("Locked to beat", Theme.good)
        } else {
            ("Adjusting tempo", Theme.accent)
        }
        return VStack(spacing: 4) {
            StatLabel(text: "In sync")
            Text(run.isRunning && run.mode != .off ? "\(Int(run.syncPercent))%" : "--")
                .font(.system(size: 30, weight: .bold))
                .monospacedDigit()
            Label(status, systemImage: run.inSync ? "checkmark.circle.fill" : "waveform")
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }
}

struct TempoChart: View {
    @EnvironmentObject private var run: RunSession

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                StatLabel(text: "Cadence vs. music")
                Spacer()
                legend("You", color: Theme.accent, dashed: false)
                legend("Music", color: Theme.ink, dashed: true)
            }
            if run.history.count < 2 {
                Text("Start a run to watch your tempo and the music lock together.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: 130)
            } else {
                TempoLines(history: run.history)
                    .frame(height: 140)
            }
        }
    }

    private func legend(_ title: String, color: Color, dashed: Bool) -> some View {
        HStack(spacing: 4) {
            Capsule().fill(color).frame(width: dashed ? 6 : 14, height: 3)
            if dashed { Capsule().fill(color).frame(width: 6, height: 3) }
            Text(title).font(.caption).foregroundStyle(Theme.muted)
        }
    }
}

/// Runner tempo as an orange filled line, music tempo as a dashed dark line.
struct TempoLines: View {
    let history: [TempoSample]
    var showAxis = true

    private var domain: ClosedRange<Double> {
        let values = history.flatMap { [$0.runner] + ($0.music.map { [$0] } ?? []) }
        return ((values.min() ?? 140) - 8)...((values.max() ?? 180) + 8)
    }

    var body: some View {
        let low = domain.lowerBound
        Chart {
            ForEach(history) { sample in
                AreaMark(x: .value("Time", sample.time),
                         yStart: .value("Base", low),
                         yEnd: .value("BPM", sample.runner),
                         series: .value("Series", "Area"))
                    .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.25), Theme.accent.opacity(0.02)],
                                                    startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value("Time", sample.time), y: .value("BPM", sample.runner),
                         series: .value("Series", "You"))
                    .foregroundStyle(Theme.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                    .interpolationMethod(.catmullRom)
                if let m = sample.music {
                    LineMark(x: .value("Time", sample.time), y: .value("BPM", m),
                             series: .value("Series", "Music"))
                        .foregroundStyle(Theme.ink)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                        .interpolationMethod(.catmullRom)
                }
            }
        }
        .chartYScale(domain: domain)
        .chartXAxis(.hidden)
        .chartYAxis(showAxis ? .automatic : .hidden)
    }
}

struct RecordButton: View {
    @EnvironmentObject private var run: RunSession
    @EnvironmentObject private var music: MusicEngine

    var body: some View {
        Button {
            withAnimation { run.toggleRun() }
        } label: {
            ZStack {
                if run.isRunning {
                    TimelineView(.animation) { _ in
                        let pulse = music.beatPosition().map { exp(-($0 - floor($0)) * 5) } ?? 0
                        Circle()
                            .stroke(Theme.accent.opacity(0.6 * pulse), lineWidth: 4)
                            .frame(width: 84 + 24 * (1 - pulse), height: 84 + 24 * (1 - pulse))
                    }
                }
                Circle()
                    .fill(run.isRunning ? Theme.ink : Theme.accent)
                    .frame(width: 84, height: 84)
                    .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                if run.isRunning {
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 4).fill(.white).frame(width: 20, height: 20)
                        Text("FINISH").font(.system(size: 11, weight: .heavy))
                    }
                } else {
                    Text("START").font(.system(size: 16, weight: .heavy))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 112, height: 112)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.return, modifiers: [])
    }
}

struct SensorSection: View {
    @EnvironmentObject private var run: RunSession

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StatLabel(text: "Sensor")
            Picker("Input", selection: $run.source) {
                ForEach(InputSource.available) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch run.source {
            case .simulated:
                Text(run.isRunning
                     ? "Simulating: **\(run.phaseName)**"
                     : "Plays a scripted run: warm-up → steady → tempo → sprint → cool-down.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            case .manual:
                slider("Cadence", value: $run.cadence, range: 120...200, unit: "spm")
                if run.mode == .heartRate {
                    slider("Heart rate", value: $run.heartRate, range: 90...195, unit: "bpm")
                }
            case .motion:
                Text(run.motionStatus ?? "Reading cadence from your iPhone's motion sensors.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }

            if run.mode == .pace {
                slider("Target cadence", value: $run.targetPace, range: 140...195, unit: "spm")
            }
        }
    }

    private func slider(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text("\(Int(value.wrappedValue)) \(unit)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
            }
            Slider(value: value, in: range, step: 1).tint(Theme.accent)
        }
    }
}

// MARK: - Music

struct Artwork: View {
    let hue: Double
    var size: CGFloat = 56
    var playing = false

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.18, style: .continuous)
            .fill(LinearGradient(colors: [Color(hue: hue, saturation: 0.75, brightness: 0.95),
                                          Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1),
                                                saturation: 0.85, brightness: 0.55)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "figure.run")
                        .font(.system(size: size * 0.46, weight: .bold))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(x: -size * 0.06, y: size * 0.03)
                        .symbolEffect(.pulse, isActive: playing)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.24, weight: .bold))
                        .padding(size * 0.1)
                }
                .foregroundStyle(.white.opacity(0.95))
            }
    }
}

struct NowPlayingCard: View {
    @EnvironmentObject private var music: MusicEngine
    @EnvironmentObject private var run: RunSession

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StatLabel(text: "Now playing")
            HStack(spacing: 12) {
                Artwork(hue: music.current?.hue ?? 0.05, size: 52, playing: music.isPlaying)
                VStack(alignment: .leading, spacing: 3) {
                    Text(music.current?.title ?? "Nothing playing")
                        .font(.system(size: 16, weight: .bold))
                    Text(music.current?.artist ?? "Pick a song or start a run")
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                    if let track = music.current {
                        Text("\(Int(track.bpm)) → \(Int(music.musicBPM.rounded())) BPM"
                             + (music.multiplier == 2 ? " · half-time" : ""))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.accent)
                    }
                }
                Spacer()
                HStack(spacing: 16) {
                    Button { music.skip(-1) } label: {
                        Image(systemName: "backward.fill").font(.body).foregroundStyle(Theme.muted)
                    }
                    Button { music.togglePlay() } label: {
                        Image(systemName: music.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.system(size: 42))
                            .foregroundStyle(Theme.accent)
                    }
                    .keyboardShortcut(.space, modifiers: [])
                    Button { music.skip(1) } label: {
                        Image(systemName: "forward.fill").font(.body).foregroundStyle(Theme.muted)
                    }
                }
                .buttonStyle(.plain)
            }
            Theme.line.frame(height: 1)
            Toggle(isOn: $run.autoDJ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Auto-DJ").font(.subheadline.weight(.semibold))
                    Text("Switch to the song that best fits your pace")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
            .toggleStyle(.switch)
            .tint(Theme.accent)
        }
    }
}

struct MusicLibrary: View {
    @EnvironmentObject private var music: MusicEngine
    let onAdd: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                NowPlayingCard().section()
                Button(action: onAdd) {
                    HStack(spacing: 12) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Add your music").font(.subheadline.weight(.bold))
                            Text("We'll detect the tempo automatically")
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.muted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .section()
                VStack(alignment: .leading, spacing: 0) {
                    StatLabel(text: "Your library · \(music.tracks.count) songs")
                        .padding(.bottom, 6)
                    ForEach(Array(music.tracks.enumerated()), id: \.element.id) { index, track in
                        if index > 0 { Theme.line.frame(height: 1).padding(.leading, 56) }
                        TrackRow(track: track)
                    }
                }
                .section()
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }
}

struct TrackRow: View {
    @EnvironmentObject private var music: MusicEngine
    @EnvironmentObject private var run: RunSession
    let track: Track

    var body: some View {
        let isCurrent = music.current == track
        Button { music.play(track) } label: {
            HStack(spacing: 12) {
                Artwork(hue: track.hue, size: 44, playing: isCurrent && music.isPlaying)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(isCurrent ? Theme.accent : Theme.ink)
                    Text(track.artist).font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                if let target = run.target, music.fit(track, target: target) < 0.04 {
                    Text("GREAT MATCH")
                        .font(.system(size: 10, weight: .heavy))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(Theme.good.opacity(0.12)))
                        .foregroundStyle(Theme.good)
                }
                VStack(alignment: .trailing, spacing: 0) {
                    Text("\(Int(track.bpm))").font(.system(size: 17, weight: .bold)).monospacedDigit()
                    Text("BPM").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.muted)
                }
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Home feed

struct ActivityFeed: View {
    @EnvironmentObject private var run: RunSession
    let onRecord: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                if run.activities.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "figure.run")
                            .font(.system(size: 44, weight: .bold))
                            .foregroundStyle(Theme.accent)
                        Text("No runs yet").font(.system(size: 20, weight: .heavy))
                        Text("Record a run and it shows up here with your cadence, the music you ran to and your sync score.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.center)
                        Button(action: onRecord) {
                            Text("Record a run")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 22).padding(.vertical, 11)
                                .background(Capsule().fill(Theme.accent))
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .section()
                }
                ForEach($run.activities) { $activity in
                    ActivityCard(activity: $activity)
                }
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }
}

struct ActivityCard: View {
    @Binding var activity: RunSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image("Logo")
                    .resizable()
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text("You").font(.subheadline.weight(.bold))
                    HStack(spacing: 4) {
                        Image(systemName: activity.mode.icon)
                        Text("\(activity.date.formatted(date: .abbreviated, time: .shortened)) · \(activity.mode.rawValue) sync")
                    }
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                }
            }

            Text(activity.title).font(.system(size: 22, weight: .heavy))

            HStack(alignment: .top, spacing: 0) {
                stat("Time", clock(activity.duration))
                divider
                stat("Steps", Int(activity.steps).formatted())
                divider
                stat("Avg Cadence", "\(Int(activity.avgCadence.rounded())) spm")
                divider
                stat("In Sync", activity.mode == .off ? "--" : "\(Int(activity.syncPercent))%")
            }
            .fixedSize(horizontal: false, vertical: true)

            if activity.history.count >= 2 {
                TempoLines(history: activity.history, showAxis: false)
                    .frame(height: 110)
                    .padding(.vertical, 4)
            }

            if !activity.tracks.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "music.note.list").foregroundStyle(Theme.accent)
                    Text(activity.tracks.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }

            Theme.line.frame(height: 1)

            HStack(spacing: 22) {
                Button {
                    withAnimation(.spring(duration: 0.3)) { activity.kudos.toggle() }
                } label: {
                    Label(activity.kudos ? "1 kudos" : "Give kudos",
                          systemImage: activity.kudos ? "hand.thumbsup.fill" : "hand.thumbsup")
                        .foregroundStyle(activity.kudos ? Theme.accent : Theme.muted)
                        .contentTransition(.symbolEffect(.replace))
                }
                Spacer()
                Image(systemName: "bubble.right")
                Image(systemName: "square.and.arrow.up")
            }
            .buttonStyle(.plain)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.muted)
        }
        .section()
    }

    private var divider: some View {
        Theme.line.frame(width: 1).padding(.horizontal, 10)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(Theme.muted)
            Text(value).font(.system(size: 17, weight: .bold)).monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
}

// MARK: - Import

struct ImportSheet: View {
    let item: ImportItem
    @EnvironmentObject private var music: MusicEngine
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var bpm: Double = 160
    @State private var detected: Double?
    @State private var loaded: LoadedAudio?
    @State private var error: String?
    @State private var taps: [Date] = []
    @State private var previewing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Add to library").font(.system(size: 22, weight: .heavy))
            if let error {
                Text(error).foregroundStyle(.red)
            } else if loaded == nil {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Analyzing tempo…").foregroundStyle(Theme.muted)
                }
            } else {
                TextField("Title", text: $title).textFieldStyle(.roundedBorder)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        StatLabel(text: "Tempo")
                        Spacer()
                        Text("\(Int(bpm)) BPM").font(.title3.bold().monospacedDigit())
                    }
                    Slider(value: $bpm, in: 60...200, step: 1).tint(Theme.accent)
                    Text(detected.map { "Auto-detected \(Int($0)) BPM. Not right? Preview and tap along to the beat." }
                         ?? "Couldn't detect the tempo. Preview and tap along to the beat.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                HStack {
                    Button(previewing ? "Stop preview" : "Preview") { togglePreview() }
                    Button("Tap tempo") { tap() }
                }
            }
            HStack {
                Spacer()
                Button("Cancel") {
                    music.stopPreview()
                    dismiss()
                }
                Button("Add") { add() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(loaded == nil)
            }
        }
        .padding(24)
        .frame(minWidth: 380)
        .task { await load() }
    }

    private func load() async {
        title = item.url.deletingPathExtension().lastPathComponent
        do {
            let result = try await AudioLoader.load(url: item.url)
            loaded = result
            if let found = result.bpm {
                bpm = found
                detected = found
            }
        } catch {
            self.error = "Couldn't open this file: \(error.localizedDescription)"
        }
    }

    private func togglePreview() {
        guard let loaded else { return }
        if previewing {
            music.stopPreview()
        } else {
            music.preview(loaded.buffer)
        }
        previewing.toggle()
    }

    private func tap() {
        let now = Date()
        if let last = taps.last, now.timeIntervalSince(last) > 2 { taps.removeAll() }
        taps.append(now)
        taps = Array(taps.suffix(8))
        guard taps.count >= 3, let first = taps.first, let last = taps.last else { return }
        bpm = (60 / (last.timeIntervalSince(first) / Double(taps.count - 1))).rounded()
    }

    private func add() {
        guard let loaded else { return }
        music.stopPreview()
        let track = music.addImported(title: title.isEmpty ? "Untitled" : title, bpm: bpm, buffer: loaded.buffer)
        music.play(track)
        dismiss()
    }
}
