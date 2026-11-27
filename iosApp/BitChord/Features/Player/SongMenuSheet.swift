import SwiftUI
import BitChordShared

/// The quick-action sheet behind the "…" button — the iOS-style port of the
/// Android player's iOS-mimicking song menu (like, share, video conversion,
/// queue actions).
struct SongMenuSheet: View {
    let song: Song?

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            Capsule()
                .fill(Color.white.opacity(0.25))
                .frame(width: 36, height: 5)
                .padding(.top, 10)

            if let song {
                HStack(spacing: 12) {
                    AsyncArtwork(urlString: song.thumbnailUrl, cornerRadius: 8)
                        .frame(width: 54, height: 54)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(song.artist)
                            .font(.system(size: 13))
                            .foregroundColor(Theme.onSurfaceVariant)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                .padding(.horizontal, 18)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    MenuTile(
                        icon: library.isFavorite(song) ? "star.fill" : "star",
                        title: library.isFavorite(song) ? "Favorited" : "Like",
                        tint: library.isFavorite(song) ? settings.accentColor : .white
                    ) {
                        library.toggleFavorite(song)
                    }
                    MenuTile(icon: "arrow.up.arrow.down", title: player.videoMode ? "To audio" : "To video") {
                        player.toggleVideoMode()
                    }
                    MenuTile(icon: "text.line.first.and.arrowtriangle.forward", title: "Play next") {
                        player.playNext(song)
                    }
                    MenuTile(icon: "text.line.last.and.arrowtriangle.forward", title: "Add to queue") {
                        player.enqueue(song)
                    }
                }
                .padding(.horizontal, 18)

                if player.videoMode {
                    Text("Video mode streams the progressive music video rendition; audio mode uses the highest-bitrate AAC stream.")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                }
            }
            Spacer(minLength: 8)
        }
    }
}

private struct MenuTile: View {
    let icon: String
    let title: String
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(tint)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .glass(cornerRadius: 18)
        }
        .buttonStyle(.pressable)
    }
}
