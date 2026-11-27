import SwiftUI
import BitChordShared

/// The up-next queue sheet: drag-reorder rows, swipe to remove, "clear
/// upcoming", and previously-played section — the iOS mirror of the Android
/// player's queue panel.
struct QueueSheet: View {
    @Binding var isPresented: Bool

    @EnvironmentObject var player: PlayerEngine

    var body: some View {
        VStack(spacing: 12) {
            Capsule()
                .fill(Color.white.opacity(0.3))
                .frame(width: 38, height: 5)
                .padding(.top, 10)

            HStack {
                Text("Playing next")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                if player.queueSongs.count > 1 {
                    Button {
                        player.clearUpcoming()
                    } label: {
                        Text("Clear")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.onSurfaceVariant)
                    }
                }
                Button {
                    withAnimation(Theme.playerSpring) { isPresented = false }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .frame(width: 30, height: 30)
                }
            }
            .padding(.horizontal, 20)

            ScrollViewReader { proxy in
                List {
                    ForEach(Array(player.queueSongs.enumerated()), id: \.element.videoId) { index, song in
                        QueueRow(song: song, isCurrent: index == player.queueIndex)
                            .id(index)
                            .listRowBackground(Color.clear)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                if index != player.queueIndex {
                                    Button(role: .destructive) {
                                        player.removeQueueItem(at: index)
                                    } label: {
                                        Label("Remove", systemImage: "trash")
                                    }
                                }
                            }
                    }
                    .onMove { source, destination in
                        player.moveQueueItem(from: source, to: destination)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .onAppear {
                    if player.queueIndex >= 0 {
                        proxy.scrollTo(player.queueIndex, anchor: .center)
                    }
                }
            }
        }
        .frame(maxHeight: 520)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.8)
        )
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .environment(\.editMode, .constant(.active))
    }
}

private struct QueueRow: View {
    let song: Song
    let isCurrent: Bool

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                AsyncArtwork(urlString: song.thumbnailUrl, cornerRadius: 6)
                    .frame(width: 42, height: 42)
                if isCurrent {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .frame(width: 42, height: 42)
                    MiniEqualizer(playing: player.isPlaying)
                        .frame(width: 18, height: 14)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.system(size: 14, weight: isCurrent ? .bold : .medium))
                    .foregroundColor(isCurrent ? settings.accentColor : .white)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.onSurfaceVariant)
                    .lineLimit(1)
            }
            Spacer()
            if let duration = song.durationText, !duration.isEmpty {
                Text(duration)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundColor(Theme.onSurfaceVariant)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let index = player.queueSongs.firstIndex(where: { $0.videoId == song.videoId }) {
                player.jump(to: index)
            }
        }
        .padding(.vertical, 4)
    }
}
