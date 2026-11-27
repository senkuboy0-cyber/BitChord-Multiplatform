import SwiftUI
import BitChordShared

/// Library — the port of the Android LibraryScreen's on-device half: the
/// page heading, the Replay row's place taken by the favourites shelf, the
/// playlists grid with its "New playlist" tile, and the song lists under
/// each shelf — every shelf a horizontal row of fixed-width cards, exactly
/// as LibraryGridShelf draws them.
struct LibraryView: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings

    @State private var importShowing = false
    @State private var menuSong: Song?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Library")
                    .font(Theme.display)
                    .foregroundColor(Theme.onBackground)
                    .padding(.horizontal, Theme.gutter)
                    .padding(.vertical, 8)

                favoritesShelf
                playlistsShelf
                historyShelf
                localShelf
            }
            .padding(.bottom, 140)
        }
        .sheet(item: $menuSong) { song in
            SongMenuSheet(song: song)
                .presentationDetents([.medium])
        }
        .fileImporter(
            isPresented: $importShowing,
            allowedContentTypes: [.audio, .movie, .mpeg4Movie],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                library.importLocalFiles(urls)
            }
        }
    }

    // MARK: - Favourites shelf

    /// The liked-music shelf: cards in the fixed-width row, or the sign-in
    /// prompt's place when nothing has been liked yet.
    @ViewBuilder
    private var favoritesShelf: some View {
        SectionHeader(title: "Liked music", subtitle: "\(library.favorites.count) songs")
        if library.favorites.isEmpty {
            MessageStateView(message: "Songs you star will collect here.")
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(library.favorites.enumerated()), id: \.element.id) { index, track in
                        Button {
                            play(track, at: index, in: library.favorites)
                        } label: {
                            cardLabel(
                                title: track.title,
                                artist: track.artist,
                                artwork: track.thumbnailUrl
                            )
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .padding(.horizontal, Theme.gutter)
            }
        }
    }

    // MARK: - Playlists shelf

    /// PlaylistShelf on Android: the playlists as cards plus the New
    /// playlist tile that makes the first one.
    private var playlistsShelf: some View {
        VStack(spacing: 0) {
            SectionHeader(
                title: "Playlists",
                subtitle: "\(library.playlists.count) playlists",
                actionTitle: "New",
                action: { showingCreate = true }
            )
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    newPlaylistTile
                    ForEach(library.playlists) { playlist in
                        NavigationLink {
                            PlaylistDetailView(playlist: playlist)
                        } label: {
                            cardLabel(
                                title: playlist.name,
                                artist: "\(playlist.songs.count) songs",
                                artwork: playlist.songs.first?.thumbnailUrl
                            )
                        }
                        .buttonStyle(.pressable)
                    }
                }
                .padding(.horizontal, Theme.gutter)
            }
        }
        .alert("New playlist", isPresented: $showingCreate) {
            TextField("Name", text: $newName)
            Button("Create") {
                library.createPlaylist(named: newName)
                newName = ""
            }
            Button("Cancel", role: .cancel) { newName = "" }
        }
    }

    @State private var showingCreate = false
    @State private var newName = ""

    /// The + tile — PlaylistShelf's tile that creates the first playlist.
    private var newPlaylistTile: some View {
        Button {
            showingCreate = true
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.surfaceVariant)
                    Image(systemName: "plus")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundColor(Theme.onSurfaceVariant)
                }
                .aspectRatio(1, contentMode: .fit)
                Text("New playlist")
                    .font(Theme.titleSmall)
                    .foregroundColor(Theme.onBackground)
                    .lineLimit(1)
            }
            .frame(width: Theme.shelfCardWidth)
        }
        .buttonStyle(.pressable)
    }

    // MARK: - History shelf

    /// Recents on Android: the songs played recently, as a plain row list.
    @ViewBuilder
    private var historyShelf: some View {
        if !library.playHistory.isEmpty {
            SectionHeader(title: "Recents")
            VStack(spacing: 0) {
                ForEach(Array(library.playHistory.prefix(20).enumerated()), id: \.element.id) { index, track in
                    HistoryRow(track: track) {
                        play(track, at: min(index, library.playHistory.count - 1), in: library.playHistory)
                    }
                    Divider()
                        .overlay(Theme.outline)
                        .padding(.leading, Theme.gutter + 68)
                }
            }
        }
    }

    // MARK: - Local shelf

    /// The on-device folder's tracks — the imported files, and the row that
    /// brings more in through the file importer.
    @ViewBuilder
    private var localShelf: some View {
        if !library.localTracks.isEmpty {
            SectionHeader(
                title: "On device",
                subtitle: "\(library.localTracks.count) files",
                actionTitle: "Import",
                action: { importShowing = true }
            )
            VStack(spacing: 0) {
                ForEach(Array(library.localTracks.enumerated()), id: \.element.id) { index, track in
                    HistoryRow(track: track) {
                        play(track, at: index, in: library.localTracks)
                    }
                    Divider()
                        .overlay(Theme.outline)
                        .padding(.leading, Theme.gutter + 68)
                }
            }
        } else {
            Button {
                importShowing = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Import local files")
                        .font(Theme.titleSmall)
                    Spacer()
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.surfaceVariant))
            }
            .buttonStyle(.pressable)
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 24)
        }
    }

    // MARK: - Helpers

    private func cardLabel(title: String, artist: String, artwork: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            AsyncArtwork(urlString: artwork, cornerRadius: 10)
                .aspectRatio(1, contentMode: .fit)
            Text(title)
                .font(Theme.titleSmall)
                .foregroundColor(Theme.onBackground)
                .lineLimit(1)
            Text(artist)
                .font(Theme.bodyMedium)
                .foregroundColor(Theme.onSurfaceVariant)
                .lineLimit(1)
        }
        .frame(width: Theme.shelfCardWidth, alignment: .leading)
    }

    private func play(_ track: TrackItem, at index: Int, in context: [TrackItem]) {
        if track.isLocal {
            player.play(track, context: context, startIndex: index)
        } else {
            player.play(track, context: context, startIndex: index)
        }
    }
}

// MARK: - History row

/// A persisted track row — SongRow's shape from a TrackItem.
private struct HistoryRow: View {
    let track: TrackItem
    let action: () -> Void

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    AsyncArtwork(urlString: track.thumbnailUrl, cornerRadius: 8)
                        .frame(width: 52, height: 52)
                    if player.currentSong?.videoId == track.videoId {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(0.45))
                            .frame(width: 52, height: 52)
                        Image(systemName: player.isPlaying ? "waveform" : "play.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(Theme.titleMedium)
                        .foregroundColor(Theme.onBackground.opacity(0.92))
                        .lineLimit(1)
                    Text(track.artist)
                        .font(Theme.bodyMedium)
                        .foregroundColor(Theme.onSurfaceVariant)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Button {
                    if let song = makeSong() {
                        library.toggleFavorite(song)
                    }
                } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(isFavorite ? Theme.accentRed : Theme.onSurfaceVariant)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var isFavorite: Bool {
        library.favorites.contains { $0.videoId == track.videoId }
    }

    private func makeSong() -> Song? {
        MusicService.shared.makeSong(from: track)
    }
}

// MARK: - Playlist detail

/// The playlist's own page: the header (title, count, play and shuffle
/// pills) and its tracks as the numbered rows the album page uses.
struct PlaylistDetailView: View {
    let playlist: Playlist

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    AsyncArtwork(urlString: playlist.songs.first?.thumbnailUrl, cornerRadius: 10)
                        .frame(width: 110, height: 110)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(playlist.name)
                            .font(Theme.headline)
                            .foregroundColor(Theme.onBackground)
                        Text("\(playlist.songs.count) songs")
                            .font(Theme.bodyMedium)
                            .foregroundColor(Theme.onSurfaceVariant)
                        HStack(spacing: 8) {
                            PillButton(icon: "play.fill") {
                                if let first = playlist.songs.first {
                                    player.play(first, context: playlist.songs, startIndex: 0)
                                }
                            }
                            PillButton(icon: "shuffle") {
                                if let first = playlist.songs.shuffled().first {
                                    let shuffled = playlist.songs.shuffled()
                                    player.play(first, context: shuffled, startIndex: 0)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, 20)

                VStack(spacing: 0) {
                    ForEach(Array(playlist.songs.enumerated()), id: \.element.id) { index, track in
                        HistoryRow(track: track) {
                            player.play(track, context: playlist.songs, startIndex: index)
                        }
                        Divider()
                            .overlay(Theme.outline)
                            .padding(.leading, Theme.gutter + 68)
                    }
                }
            }
            .padding(.bottom, 140)
        }
        .navigationTitle(playlist.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The small round transport pills the detail header uses.
struct PillButton: View {
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.surfaceVariant))
        }
        .buttonStyle(.pressable)
    }
}
