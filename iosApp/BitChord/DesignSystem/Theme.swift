import SwiftUI

/// The BitChord dark design language, ported from the Android app's palette:
/// near-black backgrounds, iOS-system-dark surfaces, and artwork-derived
/// ambient color used through translucent glass.
enum Theme {

    /// The Android app's dark palette (see sharedUi theme colors).
    static let background = Color(red: 0, green: 0, blue: 0)
    static let surface = Color(red: 0.051, green: 0.051, blue: 0.059)        // #0D0D0F
    static let surfaceVariant = Color(red: 0.11, green: 0.11, blue: 0.118)  // #1C1C1E
    static let onSurfaceVariant = Color(red: 0.557, green: 0.557, blue: 0.576) // #8E8E93
    static let outline = Color(red: 0.173, green: 0.173, blue: 0.18)        // #2C2C2E
    static let accentRed = Color(red: 0.98, green: 0.176, blue: 0.282)      // #FA2D48

    /// Default ambient palette before artwork colors arrive.
    static let defaultAmbient: [Color] = [
        Color(red: 0.08, green: 0.08, blue: 0.10),
        Color(red: 0.16, green: 0.07, blue: 0.10),
        Color(red: 0.55, green: 0.12, blue: 0.18),
        Color(red: 0.8, green: 0.25, blue: 0.3),
    ]

    /// Springs tuned to match the Android player's critically-damped feel.
    static let playerSpring = Animation.spring(response: 0.42, dampingFraction: 1.0)
    static let quickSpring = Animation.spring(response: 0.3, dampingFraction: 0.85)
    static let softEase = Animation.easeInOut(duration: 0.32)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}
