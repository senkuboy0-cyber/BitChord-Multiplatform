import SwiftUI

/// The BitChord theme, ported from the Android app's Theme.kt exactly:
/// Apple Music's palette (black background, #0D0D0F / #1C1C1E surfaces,
/// #8E8E93 secondary text, #2C2C2E outlines) and the original BitChord red
/// #FA2D48 the Android theme reserves for its accent spots. The phone app
/// sets text in SF Pro Display; on iOS that is the system font itself.
enum Theme {

    // DarkColorScheme: background black, surface 0xFF0D0D0F,
    // surfaceVariant 0xFF1C1C1E, onSurfaceVariant 0xFF8E8E93,
    // outline 0xFF2C2C2E.
    static let background = Color.black
    static let surface = Color(hex: 0x0D0D0F)
    static let surfaceVariant = Color(hex: 0x1C1C1E)
    static let onBackground = Color.white
    static let onSurface = Color.white
    static let onSurfaceVariant = Color(hex: 0x8E8E93)
    static let outline = Color(hex: 0x2C2C2E)

    /// AccentRed from the Android theme, kept for the spots that want that
    /// specific red regardless of theme (Replay's rank badge on Android).
    static let accentRed = Color(hex: 0xFA2D48)

    // The type scale, at the phone's own sizes and weights: displayLarge 34
    // heavy, headlineMedium 22 bold, titleLarge 20 semibold, titleMedium 16
    // semibold, bodyMedium 14, labelSmall 11 semibold.
    static let display = Font.system(size: 34, weight: .heavy)
    static let headline = Font.system(size: 22, weight: .bold)
    static let titleLarge = Font.system(size: 20, weight: .bold)
    static let titleMedium = Font.system(size: 16, weight: .semibold)
    static let titleSmall = Font.system(size: 14, weight: .semibold)
    static let body = Font.system(size: 16)
    static let bodyMedium = Font.system(size: 14)
    static let labelSmall = Font.system(size: 11, weight: .semibold)

    /// PAGE_GUTTER — the 16pt page margin every Android screen pads with.
    static let gutter: CGFloat = 16
    /// SHELF_CARD_WIDTH — the fixed card width every horizontal shelf uses.
    static let shelfCardWidth: CGFloat = 150

    /// MeshGradientBackground's FallbackColors, the ambient mesh the player
    /// shows before any artwork palette arrives.
    static let defaultAmbient: [Color] = [
        Color(hex: 0x3A1C71),
        Color(hex: 0xD76D77),
        Color(hex: 0x2B5876),
        Color(hex: 0xFFAF7B),
    ]

    /// Springs tuned to the Android player's critically-damped motion.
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

/// The wordmark: the same three-bar glyph the launcher icon draws, rendered
/// from ic_logo's own 730x484 vector geometry so Home's masthead matches the
/// Android screen's exactly (LOGO_TO_FONT = 0.9 of the heading's size).
struct Wordmark: View {
    var height: CGFloat

    var body: some View {
        Canvas { context, size in
            let sx = size.width / 730
            let sy = size.height / 484
            context.scaleBy(x: sx, y: sy)
            // Each bar is the true subpath's rounded lozenge: start/end x
            // taken from the vector, corners at half the bar's height.
            let bars: [(y: CGFloat, h: CGFloat, x0: CGFloat, x1: CGFloat)] = [
                (15, 45, 140, 672),
                (155, 55, 78, 693),
                (317, 46, 7, 728),
            ]
            for bar in bars {
                let r = bar.h / 2
                var path = Path()
                path.addRoundedRect(
                    in: CGRect(x: bar.x0, y: bar.y, width: bar.x1 - bar.x0, height: bar.h),
                    cornerSize: CGSize(width: r, height: r)
                )
                context.fill(path, with: .color(.white))
            }
        }
        .frame(width: height * (730 / 484), height: height)
        .accessibilityHidden(true)
    }
}

/// The fallback mood colours Explore paints when the server sends no stripe
/// colour — the same eight the Android screen hashes a title into.
enum MoodFallback {
    static let palette: [Color] = [
        Color(hex: 0xCC6A55),
        Color(hex: 0xC07A92),
        Color(hex: 0x9C8AC0),
        Color(hex: 0x8090C8),
        Color(hex: 0xD0A060),
        Color(hex: 0xB890A0),
        Color(hex: 0x90B080),
        Color(hex: 0xC0A888),
    ]

    /// Title -> palette entry. The Android code hashes Java's String.hashCode;
    /// reproduced here so a category keeps the same colour on both platforms.
    static func color(for title: String) -> Color {
        var hash = 0
        for scalar in title.unicodeScalars {
            hash = 31 &* hash &+ Int(scalar.value)
        }
        let positive = abs(hash) % 8
        return palette[positive]
    }
}
