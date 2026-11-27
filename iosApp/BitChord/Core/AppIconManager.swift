import UIKit

/// Runtime app-icon switching. All icons live in the asset catalog as
/// single-size appiconsets; `ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS`
/// compiles every one of them into the bundle so `setAlternateIconName`
/// can swap between them without any plist surgery.
enum AppIconManager {

    /// Asset-catalog icon names in display order.
    static let allIcons: [(name: String?, label: String)] = [
        (nil, "Default"),
        ("AppIconNeonViolet", "Neon Violet"),
        ("AppIconNeonCyan", "Neon Cyan"),
        ("AppIconNeonSilver", "Neon Silver"),
        ("AppIconLiquidGlass", "Liquid Glass"),
        ("AppIconMonochrome", "Monochrome"),
        ("AppIconAurora", "Aurora"),
        ("AppIconEmber", "Ember"),
    ]

    static func currentName() -> String? {
        UIApplication.shared.alternateIconName
    }

    static func apply(_ name: String?) {
        let current = UIApplication.shared.alternateIconName
        let target = (name == "AppIcon" || name == "") ? nil : name
        guard target != current else { return }
        UIApplication.shared.setAlternateIconName(target) { _ in
            // Errors here are cosmetic (unsupported iPad idiom etc.) and the
            // picker state is refreshed from alternateIconName anyway.
        }
    }
}
