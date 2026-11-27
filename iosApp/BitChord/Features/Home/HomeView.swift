import SwiftUI
import BitChordShared

/// Home — the port of sharedUi's HomeScreen. The masthead is the wordmark
/// (ic_logo) at LOGO_TO_FONT of the heading's size; under it, when nobody
/// is signed in, the mesh "Sign in to YouTube Music" banner with its white
/// Google pill; under that the trending shelves as cards in the Android
/// app's fixed-width horizontal shelves. A tap on the active tab scrolls
/// the feed back to its top the way MainActivity's scrollToTopEased does.
struct HomeView: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings

    @State private var trending: [Song] = []
    @State private var isLoading = true
    @State private var failed = false


    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                homeTitle
                if !GoogleSignIn.shared.isSignedIn {
                    SignInBanner {
                        Task { await presentSignIn() }
                    }
                }
                content
            }
            .padding(.bottom, 140)
        }
        .refreshable { await load() }
        .task { await load() }
    }

    // MARK: - Masthead

    /// HomeTitle on Android: the wordmark at 0.9 of displayLarge (34pt)
    /// height, 14pt under it, above the feed.
    private var homeTitle: some View {
        VStack(alignment: .leading, spacing: 0) {
            Wordmark(height: 34 * 0.9)
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 14)
        }
    }

    // MARK: - Feed

    @ViewBuilder
    private var content: some View {
        if isLoading && trending.isEmpty {
            VStack(alignment: .leading, spacing: 24) {
                SkeletonShelf()
                SkeletonShelf()
            }
        } else if failed && trending.isEmpty {
            MessageStateView(
                message: "Nothing to listen to right now.",
                actionLabel: "Retry"
            ) {
                Task { await load() }
            }
        } else {
            shelf(title: "Trending now", subtitle: "What the world is playing")
            TrendingShelf(songs: trending) { song in
                player.play(song, context: trending)
            }
        }
    }

    private func shelf(title: String, subtitle: String) -> some View {
        SectionHeader(title: title, subtitle: subtitle)
    }

    // MARK: - Actions

    private func load() async {
        if trending.isEmpty { isLoading = true }
        let songs = await MusicService.shared.trending()
        withAnimation(Theme.softEase) {
            trending = songs
            isLoading = false
            failed = songs.isEmpty
        }
    }

    private func presentSignIn() async {
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
        guard let window else { return }
        _ = await GoogleSignIn.shared.signIn(presentationContext: window)
    }
}

// MARK: - Trending shelf

/// The trending feed as the Android app's ShelfRow: a horizontally
/// scrolling row of fixed-width (150pt) square cards, snap-aligned.
private struct TrendingShelf: View {
    let songs: [Song]
    let onPlay: (Song) -> Void

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @State private var menuSong: Song?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(Array(songs.enumerated()), id: \.element.videoId) { index, song in
                    ShelfCard(song: song) {
                        onPlay(song)
                    } onLongPress: {
                        menuSong = song
                    }
                }
            }
            .padding(.horizontal, Theme.gutter)
        }
        .sheet(item: $menuSong) { song in
            SongMenuSheet(song: song)
                .presentationDetents([.medium])
        }
    }
}

// MARK: - Shelf card

/// A card in a horizontal shelf — the Android ShelfItem card: square
/// artwork with an 10pt continuous radius, titleMedium title, bodyMedium
/// subtitle, one line each, all inside SHELF_CARD_WIDTH.
struct ShelfCard: View {
    let song: Song
    var onPlay: () -> Void
    var onLongPress: () -> Void

    @EnvironmentObject var player: PlayerEngine

    var body: some View {
        Button(action: onPlay) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    AsyncArtwork(urlString: song.thumbnailUrl, cornerRadius: 10)
                        .aspectRatio(1, contentMode: .fit)
                    if player.currentSong?.videoId == song.videoId {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.black.opacity(0.45))
                        Image(systemName: player.isPlaying ? "waveform" : "play.fill")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                Text(song.title)
                    .font(Theme.titleSmall)
                    .foregroundColor(Theme.onBackground)
                    .lineLimit(1)
                    .multilineTextAlignment(.leading)
                Text(song.artist)
                    .font(Theme.bodyMedium)
                    .foregroundColor(Theme.onSurfaceVariant)
                    .lineLimit(1)
                    .multilineTextAlignment(.leading)
            }
            .frame(width: Theme.shelfCardWidth, alignment: .leading)
        }
        .buttonStyle(.pressable)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in onLongPress() }
        )
    }
}

// MARK: - Sign-in banner

/// The Android SignInBanner: a rounded-22pt mesh-gradient card with the
/// white "Sign in with Google" pill — the Google G and black text on
/// white. The only account surface the iOS app has.
struct SignInBanner: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                AmbientBackdrop(colors: [
                    Color(hex: 0xFA2D48),
                    Color(hex: 0x7B2FF7),
                    Color(hex: 0xFF7A45),
                    Color(hex: 0x2E1A8A),
                ])
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                VStack(alignment: .leading, spacing: 16) {
                    Text("Sign in to YouTube Music")
                        .font(Theme.headline)
                        .foregroundColor(.white)
                    HStack(spacing: 8) {
                        GoogleG()
                            .frame(width: 18, height: 18)
                        Text("Sign in with Google")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(.black)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.white))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(20)
            }
        }
        .buttonStyle(.pressable)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 8)
    }
}

/// The Google "G" mark, drawn from sharedUi's ic_google_g.xml paths.
struct GoogleG: View {
    var body: some View {
        Canvas { context, size in
            let sx = size.width / 48
            let sy = size.height / 48
            context.scaleBy(x: sx, y: sy)
            for (d, color) in GoogleG.paths {
                var path = Path()
                path.move(to: d[0])
                for p in d.dropFirst() {
                    path.addLine(to: p)
                }
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
        }
    }

    static let paths: [([CGPoint], Color)] = [
        (
            [
                CGPoint(x: 24, y: 9.5), CGPoint(x: 33.21, y: 13.1),
                CGPoint(x: 40.27, y: 6.25), CGPoint(x: 35.9, y: 2.38),
                CGPoint(x: 30.47, y: 0), CGPoint(x: 24, y: 0),
                CGPoint(x: 14.62, y: 0), CGPoint(x: 6.51, y: 5.38),
                CGPoint(x: 10.54, y: 19.41), CGPoint(x: 24, y: 9.5),
            ],
            Color(hex: 0xEA4335)
        ),
        (
            [
                CGPoint(x: 46.98, y: 24.55), CGPoint(x: 24, y: 24),
                CGPoint(x: 24, y: 33.02), CGPoint(x: 36.94, y: 33.02),
                CGPoint(x: 36.36, y: 35.98), CGPoint(x: 31.66, y: 38.68),
                CGPoint(x: 24, y: 39.5), CGPoint(x: 17.74, y: 39.4),
                CGPoint(x: 12.43, y: 37.72), CGPoint(x: 10.53, y: 34.16),
                CGPoint(x: 2.56, y: 34.78), CGPoint(x: 6.51, y: 42.62),
                CGPoint(x: 14.62, y: 48), CGPoint(x: 24, y: 48),
                CGPoint(x: 30.47, y: 48), CGPoint(x: 39.89, y: 45.7),
                CGPoint(x: 46.98, y: 24.55),
            ],
            Color(hex: 0x4285F4)
        ),
        (
            [
                CGPoint(x: 10.53, y: 28.59), CGPoint(x: 9.77, y: 24),
                CGPoint(x: 10.53, y: 19.41), CGPoint(x: 2.56, y: 13.22),
                CGPoint(x: 0.92, y: 16.46), CGPoint(x: 0, y: 24),
                CGPoint(x: 0.92, y: 31.54), CGPoint(x: 10.53, y: 28.59),
            ],
            Color(hex: 0xFBBC05)
        ),
        (
            [
                CGPoint(x: 24, y: 48), CGPoint(x: 30.47, y: 48),
                CGPoint(x: 39.89, y: 45.7), CGPoint(x: 44.77, y: 38.19),
                CGPoint(x: 36.36, y: 35.98), CGPoint(x: 31.66, y: 38.68),
                CGPoint(x: 24, y: 48),
            ],
            Color(hex: 0x34A853)
        ),
    ]
}

extension Song: Identifiable {
    public var id: String { videoId }
}
