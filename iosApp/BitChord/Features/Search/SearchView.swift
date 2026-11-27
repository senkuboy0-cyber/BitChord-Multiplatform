import SwiftUI
import BitChordShared

/// Search — the port of sharedUi's SearchScreen: the pill field, the filter
/// chips once there are results, live suggestions while typing, the recent
/// history once the field is empty, the "Top result" card on an unfiltered
/// search, and the sectioned rows (Songs / Artists / Albums / Playlists)
/// with 0.5pt dividers between them.
struct SearchView: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore

    @State private var query = ""
    @State private var filter: SearchFilter = .all
    @State private var suggestions: [String] = []
    @State private var results: [SearchResult] = []
    @State private var continuation: String?
    @State private var isLoading = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var failed = false
    @FocusState private var fieldFocused: Bool

    private var tracks: [Song] {
        results.compactMap { row in
            if let top = row as? SearchResultTopTrack { return top.song }
            if let track = row as? SearchResultTrack { return track.song }
            return nil
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            searchField
            if hasResults {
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

    // MARK: - Field

    /// SearchField on Android: the surfaceVariant pill with the glyph, no
    /// outline, 11pt radius.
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
                    suggestions = []
                    results = []
                    continuation = nil
                    errorMessage = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.onSurfaceVariant)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Theme.surfaceVariant)
        )
        .padding(.horizontal, Theme.gutter)
    }

    // MARK: - Content

    private var hasResults: Bool {
        !suggesting && (failed || !results.isEmpty || errorMessage != nil) && !query.isEmpty
    }

    private var suggesting: Bool {
        !fieldEmpty && !suggestions.isEmpty && results.isEmpty
    }

    private var fieldEmpty: Bool { query.trimmingCharacters(in: .whitespaces).isEmpty }

    @ViewBuilder
    private var content: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                if fieldEmpty {
                    recentSearches
                } else if suggesting && results.isEmpty {
                    suggestionList
                } else if isLoading {
                    VStack(spacing: 10) {
                        ForEach(0..<8, id: \.self) { _ in SkeletonRow() }
                    }
                } else if let errorMessage {
                    MessageStateView(message: errorMessage, actionLabel: "Retry") {
                        Task { await runSearch() }
                    }
                } else if results.isEmpty {
                    MessageStateView(message: "No results for “\(query)”.")
                } else {
                    resultsList
                    if isLoadingMore {
                        VStack(spacing: 10) {
                            ForEach(0..<3, id: \.self) { _ in SkeletonRow() }
                        }
                    }
                }
            }
            .padding(.bottom, 140)
        }
    }

    /// searchSuggestions on Android: the live typeahead as plain rows.
    private var suggestionList: some View {
        VStack(spacing: 0) {
            ForEach(suggestions, id: \.self) { term in
                Button {
                    query = term
                    Task { await runSearch() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13))
                            .foregroundColor(Theme.onSurfaceVariant)
                        Text(term)
                            .font(Theme.bodyMedium)
                            .foregroundColor(Theme.onBackground)
                            .lineLimit(1)
                        Spacer()
                    }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// recentSearches on Android: the stored history with its remove cross.
    private var recentSearches: some View {
        Group {
            if library.searchHistory.isEmpty {
                MessageStateView(message: "Search for songs, artists, albums and playlists.")
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Recent searches")
                        .font(Theme.titleMedium)
                        .foregroundColor(Theme.onBackground)
                        .padding(.horizontal, Theme.gutter)
                        .padding(.bottom, 6)
                    ForEach(library.searchHistory, id: \.self) { term in
                        Button {
                            query = term
                            Task { await runSearch() }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.system(size: 13))
                                    .foregroundColor(Theme.onSurfaceVariant)
                                Text(term)
                                    .font(Theme.bodyMedium)
                                    .foregroundColor(Theme.onBackground)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    library.removeSearch(term)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(Theme.onSurfaceVariant)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, Theme.gutter)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    /// The results: the Top result card first on an unfiltered search, then
    /// the sectioned rows — searchSections on Android.
    private var resultsList: some View {
        VStack(spacing: 0) {
            if filter == .all, let top = topResult {
                TopResultCard(song: top) {
                    player.play(top, context: tracks)
                }
            }
            ForEach(sections, id: \.title) { section in
                if let title = section.title {
                    Text(title)
                        .font(Theme.titleSmall)
                        .foregroundColor(Theme.onSurface)
                        .padding(.horizontal, Theme.gutter)
                        .padding(.top, 16)
                        .padding(.bottom, 6)
                }
                VStack(spacing: 0) {
                    ForEach(Array(section.rows.enumerated()), id: \.offset) { index, row in
                        rowView(row)
                        if index < section.rows.count - 1 {
                            Divider()
                                .overlay(Theme.outline)
                                .padding(.leading, Theme.gutter + 68)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func rowView(_ row: SearchResult) -> some View {
        if let top = row as? SearchResultTopTrack {
            SongRow(song: top.song, context: tracks, searchPlayingStyle: true)
        } else if let track = row as? SearchResultTrack {
            SongRow(song: track.song, context: tracks, searchPlayingStyle: true)
        } else if let browse = row as? SearchResultBrowse {
            BrowseRow(item: browse.item) {
                Task { await openBrowse(browse.item) }
            }
        }
    }

    private struct SearchSection {
        let title: String?
        let rows: [SearchResult]

        init(_ title: String?, _ rows: [SearchResult]) {
            self.title = title
            self.rows = rows
        }
    }

    /// searchSections: the mixed page only read at a glance, so it is
    /// grouped by type — exactly the Android grouping.
    private var sections: [SearchSection] {
        if filter != .all { return [SearchSection(nil, results)] }
        let browses = results.compactMap { row -> BrowseItem? in
            (row as? SearchResultBrowse)?.item
        }
        let trackRows = results.filter { $0 is SearchResultTrack }
        return [
            SearchSection("Songs", trackRows),
            SearchSection("Artists", browses.filter { $0.type == .artist }.compactMap { item in
                browseRow(for: item)
            }),
            SearchSection("Albums", browses.filter { $0.type == .album }.compactMap { item in
                browseRow(for: item)
            }),
            SearchSection("Playlists", browses.filter { $0.type == .playlist }.compactMap { item in
                browseRow(for: item)
            }),
        ].filter { !$0.rows.isEmpty }
    }

    /// A browse hit is stored as the sealed subclass carrying the item.
    private func browseRow(for item: BrowseItem) -> SearchResult? {
        results.first { ($0 as? SearchResultBrowse)?.item.browseId == item.browseId }
    }

    private var topResult: Song? {
        (results.first { $0 is SearchResultTopTrack } as? SearchResultTopTrack)?.song
    }

    // MARK: - Actions

    private func refreshSuggestions(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            suggestions = []
            return
        }
        suggestions = await MusicService.shared.suggestions(trimmed)
    }

    private func runSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        library.addSearch(trimmed)
        isLoading = true
        errorMessage = nil
        suggestions = []
        do {
            let page = try await MusicService.shared.search(trimmed, filter: filter)
            withAnimation(Theme.softEase) {
                results = page.results
                continuation = page.continuation
                isLoading = false
                failed = false
            }
        } catch {
            isLoading = false
            failed = true
            errorMessage = "The search could not be completed."
        }
    }

    private func openBrowse(_ item: BrowseItem) async {
        // A browse hit opens its page; the shared client has no release page
        // yet, so its name is searched the way the mood sheet does.
        let page = try? await MusicService.shared.search(item.title, filter: .all)
        if let songs = page?.songsOnly(), !songs.isEmpty {
            player.play(songs[0], context: songs)
        }
    }
}

// MARK: - Top result card

/// TopResultCard on Android: "Top result" over a 72pt artwork, titleLarge
/// title, bodyMedium artist, and the ⋯ at the end — filling the width.
struct TopResultCard: View {
    let song: Song
    let onPlay: () -> Void

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @State private var menuOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Top result")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.onSurface)
            HStack(spacing: 14) {
                AsyncArtwork(urlString: song.thumbnailUrl, cornerRadius: 10)
                    .frame(width: 72, height: 72)
                VStack(alignment: .leading, spacing: 4) {
                    Text(song.title)
                        .font(Theme.titleLarge)
                        .foregroundColor(Theme.onSurface)
                        .lineLimit(2)
                    Text(song.artist)
                        .font(Theme.bodyMedium)
                        .foregroundColor(Theme.onSurfaceVariant)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Menu {
                    SongMenuContent(song: song)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Theme.onSurface)
                        .frame(width: 30, height: 30)
                        .contentShape(Rectangle())
                }
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 18)
        .padding(.bottom, 8)
        .contentShape(Rectangle())
        .onTapGesture(perform: onPlay)
    }
}

/// A boxed search row that can drive ForEach identity: the sealed Kotlin
/// interface imports as a protocol, so it cannot be Identifiable directly.
struct AnySearchRow: Identifiable {
    let row: SearchResult
    var id: String {
        if let top = row as? SearchResultTopTrack { return "top_\(top.song.videoId)" }
        if let track = row as? SearchResultTrack { return "track_\(track.song.videoId)" }
        if let browse = row as? SearchResultBrowse { return "browse_\(browse.item.browseId)" }
        return String(describing: row)
    }
}
