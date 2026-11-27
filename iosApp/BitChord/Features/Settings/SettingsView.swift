import SwiftUI

/// Settings: appearance (accent, app icon), playback, data sources and
/// about — grouped in the iOS-style frosted list, matching the Android
/// settings' structure.
struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var player: PlayerEngine

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Settings")
                        .font(.system(size: 34, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)

                    appearanceSection
                    playbackSection
                    aboutSection
                }
                .padding(.top, 8)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        SettingsGroup(title: "Appearance") {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Accent color")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                    HStack(spacing: 10) {
                        ForEach(Array(AppSettings.accentPalette.enumerated()), id: \.offset) { index, entry in
                            let selected = settings.accentIndex == index
                            Button {
                                withAnimation(Theme.quickSpring) { settings.accentIndex = index }
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(entry.color)
                                        .frame(width: 34, height: 34)
                                    if selected {
                                        Circle()
                                            .strokeBorder(Color.white, lineWidth: 2.5)
                                            .frame(width: 34, height: 34)
                                    }
                                }
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("App icon")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: 4), spacing: 14) {
                        ForEach(AppIconManager.allIcons, id: \.label) { entry in
                            IconPickerCell(
                                name: entry.name,
                                label: entry.label,
                                isSelected: settings.appIconName == entry.name
                            ) {
                                settings.appIconName = entry.name
                            }
                        }
                    }
                }

                SettingsToggle(title: "Lyric strip", subtitle: "Show the current line above the scrubber", isOn: $settings.showLyricStrip)
                SettingsToggle(title: "Reduce motion", subtitle: "Fades instead of springs and drifting ambience", isOn: $settings.reduceMotion)
            }
            .padding(16)
        }
    }

    // MARK: - Playback

    private var playbackSection: some View {
        SettingsGroup(title: "Playback") {
            VStack(spacing: 0) {
                SettingsToggle(title: "Prefer video", subtitle: "Start tracks with the music video rendition when available", isOn: $settings.preferVideo)
                Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 16)
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Streaming source")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white)
                        Text("YouTube (InnerTube) with Piped fallback · lyrics by LRCLIB")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.onSurfaceVariant)
                    }
                    Spacer()
                }
                .padding(16)
                Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 16)
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Audio session")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white)
                        Text("Background playback with lock-screen controls")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.onSurfaceVariant)
                    }
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                }
                .padding(16)
            }
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        SettingsGroup(title: "About") {
            VStack(spacing: 0) {
                aboutRow(title: "BitChord Multiplatform", subtitle: "Version 1.0 · iOS")
                Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 16)
                aboutRow(title: "Original project", subtitle: "kushagrasinghx/BitChord (GPL-3.0)")
                Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 16)
                aboutRow(title: "Shared core", subtitle: "Kotlin Multiplatform — search, streams, lyrics, queue")
                Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 16)
                aboutRow(title: "Disclaimer", subtitle: "Not affiliated with YouTube or Google. Use at your own discretion.")
            }
        }
    }

    private func aboutRow(title: String, subtitle: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.onSurfaceVariant)
            }
            Spacer()
        }
        .padding(16)
    }
}

// MARK: - Building blocks

struct SettingsGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 12, weight: .bold))
                .kerning(0.8)
                .foregroundColor(Theme.onSurfaceVariant)
                .padding(.horizontal, 4)
            content
                .glass(cornerRadius: 20)
        }
        .padding(.horizontal, 16)
    }
}

struct SettingsToggle: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundColor(Theme.onSurfaceVariant)
                }
            }
        }
        .tint(.white)
        .padding(16)
    }
}

struct IconPickerCell: View {
    let name: String?
    let label: String
    let isSelected: Bool
    let action: () -> Void

    private var iconImage: UIImage? {
        // Render the actual icon from the bundle's asset catalog.
        if let name {
            return UIImage(named: name)
        }
        return UIImage(named: "AppIcon")
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                if let iconImage {
                    Image(uiImage: iconImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 58, height: 58)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(isSelected ? Color.white : Color.clear, lineWidth: 2.5)
                        )
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
                }
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(isSelected ? .white : Theme.onSurfaceVariant)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.pressable)
    }
}
