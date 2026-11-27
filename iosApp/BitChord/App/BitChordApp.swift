import SwiftUI
import AVFoundation

/// Root scene: owns the player engine, the library and the theme.
@main
struct BitChordApp: App {
    @StateObject private var player = PlayerEngine.shared
    @StateObject private var library = LibraryStore.shared
    @StateObject private var settings = AppSettings.shared

    init() {
        // Dark, music-first: keep the status bar readable over black glass.
        UITabBar.appearance().isHidden = true
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(player)
                .environmentObject(library)
                .environmentObject(settings)
                .preferredColorScheme(.dark)
                .tint(settings.accentColor)
        }
    }
}
