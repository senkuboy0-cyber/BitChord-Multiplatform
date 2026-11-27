import SwiftUI

/// App-wide settings, persisted through `UserDefaults`. The Android app's
/// own settings carry far more (sources, scrobbling, backup); this keeps
/// the handful its iOS sibling actually uses.
@MainActor
final class AppSettings: ObservableObject {

    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    // MARK: Accent color

    /// The original BitChord red leads; the rest are the accents the phone
    /// app's theme picker offers alongside it.
    static let accentPalette: [(name: String, color: Color)] = [
        ("BitChord Red", Color(hex: 0xFA2D48)),
        ("Violet", Color(hex: 0x9B5CF6)),
        ("Cyan", Color(hex: 0x00D4FF)),
        ("Green", Color(hex: 0x00E6A0)),
        ("Amber", Color(hex: 0xFFB340)),
        ("Silver", Color(hex: 0xC7CCD5)),
    ]

    @Published var accentIndex: Int {
        didSet { defaults.set(accentIndex, forKey: "settings.accentIndex") }
    }

    var accentColor: Color {
        Self.accentPalette[safe: accentIndex]?.color ?? Self.accentPalette[0].color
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
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
