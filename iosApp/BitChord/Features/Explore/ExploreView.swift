import SwiftUI
import BitChordShared

/// Explore — the port of sharedUi's ExploreScreen: a grid of mood and genre
/// cards, each a solid colour stripe down its left with the category's cover
/// filling the rest as a duotone of the stripe's colour, white bold title
/// over a soft shade. MOOD_CARD_ASPECT 1.72, stripe 28% of the width, and
/// the server's own stripe colour when it sends one.
struct ExploreView: View {
    @EnvironmentObject var player: PlayerEngine

    @State private var sections: [MoodGenreSection] = []
    @State private var isLoading = true
    @State private var failed = false
    @State private var activeMood: MoodGenre?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Explore")
                    .font(Theme.display)
                    .foregroundColor(Theme.onBackground)
                    .padding(.horizontal, Theme.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, 6)

                if isLoading && sections.isEmpty {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(0..<8, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Theme.surfaceVariant)
                                .aspectRatio(1.72, contentMode: .fit)
                        }
                    }
                    .shimmer()
                    .padding(.horizontal, Theme.gutter)
                } else if failed && sections.isEmpty {
                    MessageStateView(
                        message: "Nothing to explore right now.",
                        actionLabel: "Retry"
                    ) {
                        Task { await load() }
                    }
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(moods, id: \.browseId) { mood in
                            MoodGenreCard(item: mood) {
                                activeMood = mood
                            }
                        }
                    }
                    .padding(.horizontal, Theme.gutter)
                }
            }
            .padding(.bottom, 140)
        }
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $activeMood) { mood in
            MoodSongsView(mood: mood)
                .presentationDetents([.large])
        }
    }

    /// Moods and genres read as one grid; the server's grouping only decides
    /// the order — ExploreScreen's flatMap before the grid.
    private var moods: [MoodGenre] {
        sections.flatMap(\.items)
    }

    private func load() async {
        if sections.isEmpty { isLoading = true }
        let result = await MusicService.shared.moodAndGenres()
        withAnimation(Theme.softEase) {
            sections = result
            isLoading = false
            failed = result.isEmpty
        }
    }
}

extension MoodGenre: Identifiable {
    public var id: String { browseId }
}

// MARK: - Mood card

/// MoodGenreSleeve on Android: the stripe is the mood colour itself lerped
/// 8% toward black, the cover area is a duotone of the colour (shadow 68%
/// and highlight 32%), the title white and bold with a soft shade under it.
struct MoodGenreCard: View {
    let item: MoodGenre
    let action: () -> Void

    private var stripe: Color {
        let base = item.stripeColor.map { Color(hex: UInt32(truncatingIfNeeded: Int64($0.intValue) & 0xFFFFFF)) }
            ?? MoodFallback.color(for: item.title)
        // A touch of black keeps YouTube's pastel from glowing on black.
        return base.opacity(0.92)
    }

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .leading) {
                stripe
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                        .frame(width: 0)
                }
                // The cover fills the 72% right of the stripe as a duotone.
                GeometryReader { geo in
                    ZStack(alignment: .trailing) {
                        Rectangle()
                            .fill(duotonePlaceholder)
                        if let url = item.thumbnailUrl {
                            AsyncArtwork(urlString: url, cornerRadius: 0)
                                .frame(width: geo.size.width * 0.72, height: geo.size.height)
                                .saturation(0)
                                .overlay(stripe.blendMode(.multiply).opacity(0.55))
                        }
                    }
                }
                // White type over a soft shade, top-leading.
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title)
                        .font(Theme.titleMedium)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(
                    LinearGradient(
                        stops: [
                            .init(color: .black.opacity(0.24), location: 0),
                            .init(color: .clear, location: 0.62),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .allowsHitTesting(false)
                )
            }
            .aspectRatio(1.72, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.pressable)
    }

    private var duotonePlaceholder: Color {
        stripe.opacity(0.35)
    }
}

// MARK: - Mood songs sheet

/// The category's playlist — what the Android app opens on a mood tap, as a
/// list of that category's tracks with the sleeve's colour in the heading.
struct MoodSongsView: View {
    let mood: MoodGenre

    @EnvironmentObject var player: PlayerEngine
    @State private var songs: [Song] = []
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    VStack(spacing: 10) {
                        ForEach(0..<8, id: \.self) { _ in SkeletonRow() }
                    }
                } else if songs.isEmpty {
                    MessageStateView(message: "Nothing in \(mood.title) right now.")
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach(Array(songs.enumerated()), id: \.element.videoId) { index, song in
                                SongRow(song: song, context: songs)
                                Divider()
                                    .overlay(Theme.outline)
                                    .padding(.leading, Theme.gutter + 68)
                            }
                        }
                        .padding(.bottom, 120)
                    }
                }
            }
            .navigationTitle(mood.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
        .task { await load() }
    }

    private func load() async {
        // The category page is searched the way the Android app resolves a
        // mood: its title finds its tracks.
        if let page = try? await MusicService.shared.search("\(mood.title) music", filter: .songs) {
            withAnimation(Theme.softEase) {
                songs = page.results.compactMap { row in
                    if let top = row as? SearchResultTopTrack { return top.song }
                    if let track = row as? SearchResultTrack { return track.song }
                    return nil
                }
                isLoading = false
            }
        } else {
            isLoading = false
        }
    }
}
