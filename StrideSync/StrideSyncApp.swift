import SwiftUI

@main
struct StrideSyncApp: App {
    @StateObject private var music: MusicEngine
    @StateObject private var run: RunSession

    init() {
        let music = MusicEngine()
        _music = StateObject(wrappedValue: music)
        _run = StateObject(wrappedValue: RunSession(music: music))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(music)
                .environmentObject(run)
        }
        #if os(macOS)
        .defaultSize(width: 480, height: 940)
        #endif
    }
}
