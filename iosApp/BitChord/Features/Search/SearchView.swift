import SwiftUI
import BitChordShared

/// Search: frosted field, filter chips, live suggestions, recent history,
/// top-result card and grouped sections — the port of the Android search
/// screen, with paging through the continuation token.
struct SearchView: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings

    @State private var query = ""
    @State private var filter: SearchFilter = .all
    @State private var suggestions: [String] = []
    @State private var topResult: Song?
    @State private var resultSongs: [Song] = []
    @State private var resultBrowse: [BrowseItem] = []
    @State private var continuation: String?
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @FocusState private var fieldFocused: Bool

    private let searchFieldId = "search-field"

    var body: some View {
        VStack(spacing: 10) {
            searchField
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                PillSegmentedControl(
                    options: [
                        (.all, "All"), (.songs, "Songs"), (.videos, "Videos"),
                        (.artists, "Artists"), (.albums, "Albums"), (.playlists, "Playlists"),
                    ],
                    selection: $filter
                )
                .padding(.top, 4)
            }
            content
        }
        .onChange(of: filter) { _ in
            Task { await runSearch() }
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.onSurfaceVariant)
            TextField("Songs, artists, albums…", text: $query)
                .font(.system(size: 15))
                .foregroundColor(.white)
                .focused($fieldFocused)
                .submitLabel(.search)
                .onSubmit { Task { await runSearch() } }
                .onChange(of: query) { newValue in
                    Task { await refreshSuggestions(newValue) }
                }
            if !query.isEmpty {
                Button {
                    query = ""
                    clearResults()
                    fieldFocused = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.onSurfaceVariant)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .glass(cornerRadius: 20)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    @ViewBuilder
    private var content: some View {
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            historyList
        } else if isLoading {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(0..<8, id: \.self) { _ in SkeletonRow() }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
        } else if let errorMessage {
            VStack(spacing: 10) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 28))
                    .foregroundColor(Theme.onSurfaceVariant)
                Text(errorMessage)
                    .font(.system(size: 14))
                    .foregroundColor(Theme.onSurfaceVariant)
                    .multilineTextAlignment(.center)
                Button("Try again") { Task { await runSearch() } }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(settings.accentColor)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            resultsList
        }
    }

    // MARK: - History

    private var historyList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if library.searchHistory.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 28))
                            .foregroundColor(Theme.onSurfaceVariant)
                        Text("Recent searches appear here")
                            .font(.system(size: 14))
                            .foregroundColor(Theme.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 90)
                } else {
                    HStack {
                        Text("Recent searches")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                        Button("Clear") { library.clearSearchHistory() }
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.onSurfaceVariant)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    ForEach(library.searchHistory, id: \.self) { entry in
                        Button {
                            query = entry
                            Task { await runSearch() }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "clock")
                                    .font(.system(size: 14))
                                    .foregroundColor(Theme.onSurfaceVariant)
                                Text(entry)
                                    .font(.system(size: 15))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Results

    private var resultsList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !suggestions.isEmpty, fieldFocused {
                    suggestionsBlock
                }

                if let topResult {
                    TopResultCard(song: topResult, context: resultSongs)
                        .padding(.horizontal, 16)
                }

                if !resultSongs.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(filter == .all ? "Songs" : "Results")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                        ForEach(resultSongs, id: \.videoId) { song in
                            SongRow(song: song, context: resultSongs)
                        }
                        .padding(.horizontal, 16)
                    }
                }

                if !resultBrowse.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Artists & albums")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                        ForEach(resultBrowse, id: \.browseId) { item in
                            BrowseRow(item: item) {
                                query = item.title
                                Task { await runSearch() }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }

                if let continuation {
                    Button {
                        Task { await loadMore(continuation) }
                    } label: {
                        HStack {
                            if isLoadingMore { ProgressView().tint(.white) }
                            Text("Load more")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .glass(cornerRadius: 18)
                    }
                    .buttonStyle(.pressable)
                    .padding(.horizontal, 16)
                    .disabled(isLoadingMore)
                } else if resultSongs.isEmpty && resultBrowse.isEmpty && !isLoading {
                    Text("No results")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private var suggestionsBlock: some View {
        VStack(spacing: 0) {
            ForEach(suggestions.prefix(6), id: \.self) { suggestion in
                Button {
                    query = suggestion
                    fieldFocused = false
                    Task { await runSearch() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13))
                            .foregroundColor(Theme.onSurfaceVariant)
                        Text(suggestion)
                            .font(.system(size: 14))
                            .foregroundColor(.white.opacity(0.9))
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .glass(cornerRadius: 18)
        .padding(.horizontal, 16)
    }

    // MARK: - Search logic

    private func runSearch() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { clearResults(); return }
        fieldFocused = false
        isLoading = true
        errorMessage = nil
        library.addSearch(text)
        do {
            let page = try await MusicService.shared.search(text, filter: filter)
            withAnimation(Theme.softEase) {
                apply(page)
            }
        } catch {
            errorMessage = "Search failed. Check your connection and try again."
        }
        isLoading = false
    }

    private func apply(_ page: SearchPage) {
        var songs: [Song] = []
        var browse: [BrowseItem] = []
        var top: Song?
        for result in page.results {
            if let track = result as? SearchResultTrack {
                if top == nil { top = track.song } else { songs.append(track.song) }
            } else if let topTrack = result as? SearchResultTopTrack {
                top = topTrack.song
            } else if let browseResult = result as? SearchResultBrowse {
                browse.append(browseResult.item)
            }
        }
        topResult = top
        resultSongs = songs
        resultBrowse = browse
        continuation = page.continuation
    }

    private func loadMore(_ token: String) async {
        guard !isLoadingMore else { return }
        isLoadingMore = true
        if let page = try? await MusicService.shared.searchMore(token) {
            for result in page.results {
                if let track = result as? SearchResultTrack {
                    resultSongs.append(track.song)
                } else if let topTrack = result as? SearchResultTopTrack {
                    resultSongs.append(topTrack.song)
                }
            }
            continuation = page.continuation
        }
        isLoadingMore = false
    }

    private func refreshSuggestions(_ text: String) async {
        guard text.count >= 2, fieldFocused else {
            suggestions = []
            return
        }
        let items = await MusicService.shared.suggestions(text)
        if query == text {
            suggestions = items
        }
    }

    private func clearResults() {
        resultSongs = []
        resultBrowse = []
        topResult = nil
        continuation = nil
        suggestions = []
        errorMessage = nil
    }
}

// MARK: - Top result card

/// The big card at the head of an unfiltered search — artwork, title, artist
/// and a play button, like the Android musicCardShelf top result.
struct TopResultCard: View {
    let song: Song
    let context: [Song]

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Button {
            player.play(song, context: context.isEmpty ? nil : context)
        } label: {
            HStack(spacing: 14) {
                AsyncArtwork(urlString: song.thumbnailUrl, cornerRadius: 12)
                    .frame(width: 92, height: 92)
                VStack(alignment: .leading, spacing: 5) {
                    Text(song.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text(song.artist)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                        Text("Play")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(settings.accentColor)
                    .padding(.top, 4)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .glass(cornerRadius: 20)
        }
        .buttonStyle(.pressable)
    }
}

// MARK: - Browse row (artist / album / playlist)

struct BrowseRow: View {
    let item: BrowseItem
    let action: () -> Void

    var icon: String {
        switch item.type {
        case .artist: return "person.circle"
        case .album: return "square.stack"
        case .playlist: return "music.note.list"
        default: return "music.note"
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    if item.type == .artist {
                        AsyncArtwork(urlString: item.thumbnailUrl, cornerRadius: 26)
                            .frame(width: 52, height: 52)
                    } else {
                        AsyncArtwork(urlString: item.thumbnailUrl, cornerRadius: 8)
                            .frame(width: 52, height: 52)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(item.subtitle.isEmpty ? item.type.typeLabel : item.subtitle)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(Theme.onSurfaceVariant)
            }
            .padding(.vertical, 5)
        }
        .buttonStyle(.plain)
    }
}

extension BrowseType {
    var typeLabel: String {
        switch self {
        case .artist: return "Artist"
        case .album: return "Album"
        case .playlist: return "Playlist"
        default: return "Music"
        }
    }
}
