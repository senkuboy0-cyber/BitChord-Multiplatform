import SwiftUI
import UniformTypeIdentifiers
import BitChordShared

/// A persisted track. Mirrors the Kotlin `Song` model's essential fields and
/// adds local-file bookkeeping; converts back through `MusicService.makeSong`.
struct TrackItem: Codable, Identifiable, Equatable, Hashable {
    var id: String { videoId }
    let videoId: String
    let title: String
    let artist: String
    let thumbnailUrl: String?
    let durationText: String?
    let isVideo: Bool
    let addedAt: Date

    /// Local import bookkeeping (security-scoped bookmark).
    let isLocal: Bool
    let localBookmark: Data?
    let localFileName: String?

    init(videoId: String, title: String, artist: String,
         thumbnailUrl: String? = nil, durationText: String? = nil,
         isVideo: Bool = false, isLocal: Bool = false,
         localBookmark: Data? = nil, localFileName: String? = nil,
         addedAt: Date = Date()) {
        self.videoId = videoId
        self.title = title
        self.artist = artist
        self.thumbnailUrl = thumbnailUrl
        self.durationText = durationText
        self.isVideo = isVideo
        self.isLocal = isLocal
        self.localBookmark = localBookmark
        self.localFileName = localFileName
        self.addedAt = addedAt
    }

    init(from song: Song) {
        self.videoId = song.videoId
        self.title = song.title
        self.artist = song.artist
        self.thumbnailUrl = song.thumbnailUrl
        self.durationText = song.durationText
        self.isVideo = song.isVideo
        self.isLocal = false
        self.localBookmark = nil
        self.localFileName = nil
        self.addedAt = Date()
    }
}

struct Playlist: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var songs: [TrackItem]
    let createdAt: Date
}

/// The on-device library: favorites, playlists, play history, search history
/// and imported local files — persisted as JSON in Application Support.
@MainActor
final class LibraryStore: ObservableObject {

    static let shared = LibraryStore()

    @Published var favorites: [TrackItem] = [] {
        didSet { persist() }
    }
    @Published var playlists: [Playlist] = [] {
        didSet { persist() }
    }
    @Published var playHistory: [TrackItem] = [] {
        didSet { persist() }
    }
    @Published var searchHistory: [String] = [] {
        didSet { persist() }
    }
    @Published var localTracks: [TrackItem] = [] {
        didSet { persist() }
    }

    private let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("BitChord", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("library.json")
        load()
    }

    // MARK: - Persistence

    private struct Snapshot: Codable {
        var favorites: [TrackItem] = []
        var playlists: [Playlist] = []
        var playHistory: [TrackItem] = []
        var searchHistory: [String] = []
        var localTracks: [TrackItem] = []
    }

    private func persist() {
        let snapshot = Snapshot(
            favorites: favorites,
            playlists: playlists,
            playHistory: playHistory,
            searchHistory: searchHistory,
            localTracks: localTracks
        )
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        favorites = snapshot.favorites
        playlists = snapshot.playlists
        playHistory = snapshot.playHistory
        searchHistory = snapshot.searchHistory
        localTracks = snapshot.localTracks
    }

    // MARK: - Favorites

    func isFavorite(_ song: Song?) -> Bool {
        guard let song else { return false }
        return favorites.contains { $0.videoId == song.videoId }
    }

    @discardableResult
    func toggleFavorite(_ song: Song) -> Bool {
        if let index = favorites.firstIndex(where: { $0.videoId == song.videoId }) {
            favorites.remove(at: index)
            return false
        }
        favorites.insert(TrackItem(from: song), at: 0)
        return true
    }

    // MARK: - Playlists

    @discardableResult
    func createPlaylist(named name: String) -> Playlist? {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let playlist = Playlist(id: UUID(), name: name.trimmingCharacters(in: .whitespaces), songs: [], createdAt: Date())
        playlists.append(playlist)
        return playlist
    }

    func addToPlaylist(_ song: Song, playlistId: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        let track = TrackItem(from: song)
        if !playlists[index].songs.contains(where: { $0.videoId == track.videoId }) {
            playlists[index].songs.append(track)
        }
    }

    func removeFromPlaylist(trackId: String, playlistId: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[index].songs.removeAll { $0.videoId == trackId }
    }

    func deletePlaylist(_ playlistId: UUID) {
        playlists.removeAll { $0.id == playlistId }
    }

    func renamePlaylist(_ playlistId: UUID, to name: String) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        playlists[index].name = name
    }

    // MARK: - History

    func recordPlay(_ song: Song) {
        let track = TrackItem(from: song)
        playHistory.removeAll { $0.videoId == track.videoId }
        playHistory.insert(track, at: 0)
        if playHistory.count > 100 {
            playHistory = Array(playHistory.prefix(100))
        }
    }

    func addSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        searchHistory.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        searchHistory.insert(trimmed, at: 0)
        if searchHistory.count > 20 {
            searchHistory = Array(searchHistory.prefix(20))
        }
    }

    func clearSearchHistory() {
        searchHistory = []
    }

    /// Removes one term from the recent list — the row's ✕ button.
    func removeSearch(_ term: String) {
        searchHistory.removeAll { $0.caseInsensitiveCompare(term) == .orderedSame }
    }

    // MARK: - Local files

    /// Imports audio/video files chosen with the file importer; stores
    /// security-scoped bookmarks so playback keeps working after restart.
    func importLocalFiles(_ urls: [URL]) {
        for url in urls {
            let didStart = url.startAccessingSecurityScopedResource()
            defer { if didStart { url.stopAccessingSecurityScopedResource() } }

            let bookmark = try? url.bookmarkData()
            let title = url.deletingPathExtension().lastPathComponent
            let artist = "Local file"

            let track = TrackItem(
                videoId: "local-\(url.lastPathComponent)-\(UUID().uuidString.prefix(8))",
                title: title,
                artist: artist,
                durationText: nil,
                isVideo: UTType(filenameExtension: url.pathExtension)?.conforms(to: .movie) ?? false,
                isLocal: true,
                localBookmark: bookmark,
                localFileName: url.lastPathComponent
            )
            localTracks.insert(track, at: 0)
        }
    }

    /// Resolves the stored bookmark back to a playable file URL. Access is
    /// kept for the session (files picked from the Files app are
    /// security-scoped); the reference-counted access stops when the app dies.
    func resolveLocalURL(_ track: TrackItem) -> URL? {
        guard track.isLocal, let bookmark = track.localBookmark else { return nil }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else { return nil }

        if stale {
            // Refresh the stored bookmark so next launch resolves instantly.
            if let fresh = try? url.bookmarkData(),
               let index = localTracks.firstIndex(where: { $0.videoId == track.videoId }) {
                localTracks[index] = TrackItem(
                    videoId: track.videoId,
                    title: track.title,
                    artist: track.artist,
                    thumbnailUrl: track.thumbnailUrl,
                    durationText: track.durationText,
                    isVideo: track.isVideo,
                    isLocal: true,
                    localBookmark: fresh,
                    localFileName: track.localFileName,
                    addedAt: track.addedAt
                )
            }
        }
        _ = url.startAccessingSecurityScopedResource()
        return url
    }
}
