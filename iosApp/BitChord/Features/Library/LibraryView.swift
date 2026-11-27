import SwiftUI
import UniformTypeIdentifiers

/// Library: favorites, playlists, local imports and play history — the
/// sections of the Android library screen that make sense without an account.
struct LibraryView: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore

    @State private var showingImporter = false
    @State private var showingNewPlaylist = false
    @State private var newPlaylistName = ""

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    Text("Library")
                        .font(.system(size: 34, weight: .heavy))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)

                    favoritesSection
                    playlistsSection
                    localSection
                    historySection
                }
                .padding(.top, 8)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.audio, .movie, .mpeg4Movie],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                library.importLocalFiles(urls)
            }
        }
        .alert("New playlist", isPresented: $showingNewPlaylist) {
            TextField("Name", text: $newPlaylistName)
            Button("Create") {
                library.createPlaylist(named: newPlaylistName)
                newPlaylistName = ""
            }
            Button("Cancel", role: .cancel) { newPlaylistName = "" }
        }
    }

    private var favoritesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Favorites", actionTitle: library.favorites.isEmpty ? nil : "Play all") {
                if !library.favorites.isEmpty {
                    player.play(library.favorites[0], context: library.favorites)
                }
            }
            if library.favorites.isEmpty {
                emptyHint(icon: "star", text: "Star songs to find them here")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(library.favorites) { track in
                            Button {
                                player.play(track, context: library.favorites)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    AsyncArtwork(urlString: track.thumbnailUrl, cornerRadius: 10)
                                        .frame(width: 118, height: 118)
                                    Text(track.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                    Text(track.artist)
                                        .font(.system(size: 11))
                                        .foregroundColor(Theme.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                                .frame(width: 118)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private var playlistsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Playlists", actionTitle: "New playlist") {
                showingNewPlaylist = true
            }
            if library.playlists.isEmpty {
                emptyHint(icon: "music.note.list", text: "Create a playlist from any song's menu")
            } else {
                VStack(spacing: 0) {
                    ForEach(library.playlists) { playlist in
                        NavigationLink {
                            PlaylistDetailView(playlist: playlist)
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Theme.surfaceVariant)
                                        .frame(width: 52, height: 52)
                                    Image(systemName: "music.note.list")
                                        .foregroundColor(Theme.onSurfaceVariant)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(playlist.name)
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundColor(.white)
                                    Text("\(playlist.songs.count) songs")
                                        .font(.system(size: 13))
                                        .foregroundColor(Theme.onSurfaceVariant)
                                }
                                Spacer()
                                if !playlist.songs.isEmpty {
                                    Button {
                                        player.play(playlist.songs[0], context: playlist.songs)
                                    } label: {
                                        Image(systemName: "play.circle.fill")
                                            .font(.system(size: 30))
                                            .foregroundColor(.white.opacity(0.9))
                                    }
                                    .buttonStyle(.pressable)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var localSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Local music", actionTitle: "Import files") {
                showingImporter = true
            }
            if library.localTracks.isEmpty {
                emptyHint(icon: "folder", text: "Import audio or video files from your device")
            } else {
                VStack(spacing: 0) {
                    ForEach(library.localTracks) { track in
                        LocalTrackRow(track: track)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Recently played")
            if library.playHistory.isEmpty {
                emptyHint(icon: "clock", text: "Your listening history appears here")
            } else {
                VStack(spacing: 0) {
                    ForEach(library.playHistory.prefix(12)) { track in
                        LocalTrackRow(track: track)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func emptyHint(icon: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
            Text(text)
                .font(.system(size: 13))
        }
        .foregroundColor(Theme.onSurfaceVariant)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.surface.opacity(0.6))
        )
        .padding(.horizontal, 16)
    }
}

/// The song list of one playlist.
struct PlaylistDetailView: View {
    let playlist: Playlist

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Theme.surfaceVariant)
                            .frame(width: 110, height: 110)
                        Image(systemName: "music.note.list")
                            .font(.system(size: 34))
                            .foregroundColor(Theme.onSurfaceVariant)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(playlist.name)
                            .font(.system(size: 24, weight: .heavy))
                            .foregroundColor(.white)
                        Text("\(playlist.songs.count) songs")
                            .font(.system(size: 13))
                            .foregroundColor(Theme.onSurfaceVariant)
                        if !playlist.songs.isEmpty {
                            Button {
                                player.play(playlist.songs[0], context: playlist.songs)
                            } label: {
                                Label("Play", systemImage: "play.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .glass(cornerRadius: 18)
                            }
                            .buttonStyle(.pressable)
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)

                ForEach(playlist.songs) { track in
                    HStack {
                        LocalTrackRow(track: track)
                        Button {
                            library.removeFromPlaylist(trackId: track.videoId, playlistId: playlist.id)
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundColor(Theme.onSurfaceVariant)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 20)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationTitle(playlist.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(role: .destructive) { confirmDelete = true } label: {
                    Image(systemName: "trash")
                }
            }
        }
        .confirmationDialog("Delete playlist?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete \(playlist.name)", role: .destructive) {
                library.deletePlaylist(playlist.id)
            }
        }
    }
}
