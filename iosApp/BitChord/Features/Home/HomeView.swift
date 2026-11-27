import SwiftUI
import BitChordShared

/// "Listen Now": a greeting header, quick-pick cards from the trending feed,
/// and the recently-played shelf — mirroring the Android home feed's first
/// shelves (Top picks / Recents) with the same 3:4 portrait cards.
struct HomeView: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings

    @State private var quickPicks: [Song] = []
    @State private var trending: [Song] = []
    @State private var isLoading = true

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 26) {
                header
                if isLoading && quickPicks.isEmpty {
                    loadingShelf
                } else {
                    quickPicksShelf
                    if !library.playHistory.isEmpty {
                        recentsShelf
                    }
                    trendingShelf
                }
            }
            .padding(.top, 8)
        }
        .refreshable { await loadFeed(force: true) }
        .task { await loadFeed() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(greeting)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.onSurfaceVariant)
            Text("Listen Now")
                .font(.system(size: 34, weight: .heavy))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 16)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Up late?"
        }
    }

    private var loadingShelf: some View {
        VStack(spacing: 14) {
            ForEach(0..<5, id: \.self) { _ in SkeletonRow() }
            .padding(.horizontal, 16)
        }
    }

    private var quickPicksShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Top picks for you")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(Array(quickPicks.prefix(12).enumerated()), id: \.element.videoId) { index, song in
                        PickCard(song: song, context: quickPicks, startIndex: index)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var recentsShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Recents")
            VStack(spacing: 0) {
                ForEach(library.playHistory.prefix(6)) { track in
                    Button {
                        player.play(track, context: Array(library.playHistory.prefix(20)))
                    } label: {
                        LocalTrackRow(track: track)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var trendingShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Trending")
            VStack(spacing: 0) {
                ForEach(Array(trending.prefix(10).enumerated()), id: \.element.videoId) { _, song in
                    SongRow(song: song, context: trending)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func loadFeed(force: Bool = false) async {
        if !force && !quickPicks.isEmpty { return }
        isLoading = true
        let songs = await MusicService.shared.trending()
        withAnimation(Theme.softEase) {
            quickPicks = Array(songs.prefix(12))
            trending = songs
            isLoading = false
        }
    }
}

/// A tall 3:4 portrait card — the Android home lead row's shape.
struct PickCard: View {
    let song: Song
    let context: [Song]
    let startIndex: Int

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Button {
            player.play(song, context: context, startIndex: startIndex)
        } label: {
            ZStack(alignment: .bottomLeading) {
                AsyncArtwork(urlString: song.thumbnailUrl, cornerRadius: 14)
                    .frame(width: 170, height: 226)
                LinearGradient(
                    colors: [.clear, .clear, .black.opacity(0.85)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(song.artist)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(1)
                }
                .padding(12)
            }
            .frame(width: 170, height: 226)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
        }
        .buttonStyle(.pressable)
    }
}

/// A row for persisted tracks (favorites, history, local files).
struct LocalTrackRow: View {
    let track: TrackItem

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                AsyncArtwork(urlString: track.thumbnailUrl, cornerRadius: 8)
                    .frame(width: 52, height: 52)
                if player.currentSong?.videoId == track.videoId {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.black.opacity(0.45))
                        .frame(width: 52, height: 52)
                    MiniEqualizer(playing: player.isPlaying)
                        .frame(width: 22, height: 16)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(player.currentSong?.videoId == track.videoId ? settings.accentColor : .white)
                    .lineLimit(1)
                Text(track.isLocal ? "Local file" : track.artist)
                    .font(.system(size: 13))
                    .foregroundColor(Theme.onSurfaceVariant)
                    .lineLimit(1)
            }
            Spacer()
            if track.isLocal {
                Image(systemName: "folder")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.onSurfaceVariant)
            }
            Menu {
                Button(role: .destructive) {
                    library.favorites.removeAll { $0.videoId == track.videoId }
                    library.playHistory.removeAll { $0.videoId == track.videoId }
                } label: {
                    Label("Remove from library lists", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.onSurfaceVariant)
                    .frame(width: 34, height: 34)
            }
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .onTapGesture {
            player.play(track, context: [track])
        }
    }
}
