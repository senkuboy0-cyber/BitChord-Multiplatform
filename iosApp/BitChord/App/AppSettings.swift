import SwiftUI

/// App-wide settings, persisted through `UserDefaults`.
@MainActor
final class AppSettings: ObservableObject {

    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    // MARK: Accent color

    static let accentPalette: [(name: String, color: Color)] = [
        ("BitChord Red", Color(red: 0.98, green: 0.176, blue: 0.282)),
        ("Neon Violet", Color(red: 0.61, green: 0.36, blue: 0.94)),
        ("Neon Cyan", Color(red: 0.0, green: 0.83, blue: 1.0)),
        ("Aurora Green", Color(red: 0.0, green: 0.9, blue: 0.63)),
        ("Ember", Color(red: 1.0, green: 0.55, blue: 0.0)),
        ("Silver", Color(red: 0.78, green: 0.8, blue: 0.84)),
    ]

    @Published var accentIndex: Int {
        didSet { defaults.set(accentIndex, forKey: "settings.accentIndex") }
    }

    var accentColor: Color {
        Self.accentPalette[safe: accentIndex]?.color ?? Self.accentPalette[0].color
    }

    // MARK: App icon

    @Published var appIconName: String? {
        didSet { AppIconManager.apply(appIconName) }
    }

    // MARK: Playback

    /// Start every track in video mode when a progressive rendition exists.
    @Published var preferVideo: Bool {
        didSet { defaults.set(preferVideo, forKey: "settings.preferVideo") }
    }

    /// Show the current lyric line strip under the scrubber.
    @Published var showLyricStrip: Bool {
        didSet { defaults.set(showLyricStrip, forKey: "settings.showLyricStrip") }
    }

    /// Motion level: full (mesh drift + springs) or reduced (fades only).
    @Published var reduceMotion: Bool {
        didSet { defaults.set(reduceMotion, forKey: "settings.reduceMotion") }
    }

    init() {
        let d = UserDefaults.standard
        self.accentIndex = d.object(forKey: "settings.accentIndex") as? Int ?? 0
        self.preferVideo = d.bool(forKey: "settings.preferVideo")
        self.showLyricStrip = d.object(forKey: "settings.showLyricStrip") as? Bool ?? true
        self.reduceMotion = d.bool(forKey: "settings.reduceMotion")
        self.appIconName = AppIconManager.currentName()
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
