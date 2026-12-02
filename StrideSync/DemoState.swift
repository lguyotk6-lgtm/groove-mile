#if DEBUG
import SwiftUI

/// Puts the app into a known state for screenshots when launched with GROOVE_DEMO set.
enum DemoState {
    @MainActor
    static func apply(run: RunSession, tab: Binding<AppTab>) async {
        let env = ProcessInfo.processInfo.environment
        guard let demo = env["GROOVE_DEMO"] else { return }
        if let mode = env["GROOVE_MODE"].flatMap(SyncMode.init(rawValue:)) { run.mode = mode }
        let seconds = Double(env["GROOVE_SECONDS"] ?? "") ?? 0
        if seconds > 0 {
            run.toggleRun()
            run.fastForward(seconds: seconds)
        }
        switch demo {
        case "home":
            if run.isRunning { run.toggleRun() }
            tab.wrappedValue = .home
        case "music":
            tab.wrappedValue = .music
        default:
            tab.wrappedValue = .record
        }
        #if os(macOS)
        if let path = env["GROOVE_SHOT"] {
            try? await Task.sleep(for: .seconds(2))
            capture(to: path)
            exit(0)
        }
        #endif
    }

    #if os(macOS)
    @MainActor
    private static func capture(to path: String) {
        guard let view = NSApp.windows.first(where: { $0.isVisible })?.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
    #endif
}
#endif
