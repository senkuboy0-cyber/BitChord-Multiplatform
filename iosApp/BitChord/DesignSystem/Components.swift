import SwiftUI
import BitChordShared

// MARK: - Artwork

/// Async artwork with a shimmering placeholder — the SwiftUI counterpart of
/// the Android rows' `AsyncImage` + `thumbnailBorder`. The track-row variant
/// sizes video covers wide (trackArtSize on Android draws 52dp songs, 92dp
/// widescreen video sleeves).
struct AsyncArtwork: View {
    let urlString: String?
    var cornerRadius: CGFloat = 8
    var wide: Bool = false

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                ZStack {
                    Rectangle().fill(Theme.surfaceVariant)
                    Image(systemName: "music.note")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(Theme.onSurfaceVariant.opacity(0.6))
                }
                .shimmer()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: urlString) {
            image = await MusicService.shared.artwork(for: urlString)
        }
    }
}

// MARK: - Shimmer

struct ShimmerModifier: ViewModifier {
    @State private var phase: CGFloat = -1

    func body(content: Content) -> some View {
        content
            .overlay(
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.07), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: geo.size.width * 0.7)
                    .offset(x: phase * geo.size.width * 1.6)
                }
                .allowsHitTesting(false)
            )
            .clipped()
            .onAppear {
                withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }
}

extension View {
    func shimmer() -> some View { modifier(ShimmerModifier()) }
}

// MARK: - Skeletons

/// A skeleton track row — songListSkeleton on Android.
struct SkeletonRow: View {
    var circular: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: circular ? 26 : 8, style: .continuous)
                .fill(Theme.surfaceVariant)
                .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4).fill(Theme.surfaceVariant)
                    .frame(width: 170, height: 12)
                RoundedRectangle(cornerRadius: 4).fill(Theme.surfaceVariant.opacity(0.6))
                    .frame(width: 110, height: 10)
            }
            Spacer()
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 6)
        .shimmer()
    }
}

/// A skeleton shelf row — feedSkeleton on Android.
struct SkeletonShelf: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RoundedRectangle(cornerRadius: 4).fill(Theme.surfaceVariant)
                .frame(width: 140, height: 14)
                .padding(.horizontal, Theme.gutter)
            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.surfaceVariant)
                        .frame(width: Theme.shelfCardWidth, height: Theme.shelfCardWidth)
                }
            }
            .padding(.horizontal, Theme.gutter)
        }
        .shimmer()
    }
}

// MARK: - Song row

/// The standard track row, drawn exactly as Common.kt's SongRow: 52pt
/// artwork (8pt radius, the playing row covers it in a scrim with the
/// equalizer bars or a play glyph), 14pt gap, titleMedium title and
/// bodyMedium artist, and the active row washed with the accent at 14%.
struct SongRow: View {
    let song: Song
    var context: [Song] = []
    var showIndex: Int? = nil
    var searchPlayingStyle: Bool = false

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore

    var isCurrent: Bool { player.currentSong?.videoId == song.videoId }

    var body: some View {
        Button {
            player.play(song, context: context.isEmpty ? nil : context)
        } label: {
            HStack(spacing: 14) {
                if let showIndex {
                    // The numbered row's slot: the index centred between the
                    // screen edge and the title, the playing state in its place.
                    ZStack {
                        if isCurrent && searchPlayingStyle {
                            MiniEqualizer(playing: player.isPlaying)
                                .frame(width: 22, height: 16)
                        } else if isCurrent {
                            Image(systemName: player.isPlaying ? "waveform" : "play.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                        } else {
                            Text("\(showIndex)")
                                .font(Theme.body)
                                .foregroundColor(Theme.onSurfaceVariant)
                                .lineLimit(1)
                        }
                    }
                    .frame(width: 36, height: 52)
                } else {
                    ZStack {
                        AsyncArtwork(urlString: song.thumbnailUrl, cornerRadius: 8)
                            .frame(width: 52, height: 52)
                        if isCurrent && searchPlayingStyle {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(0.45))
                                .frame(width: 52, height: 52)
                            MiniEqualizer(playing: player.isPlaying)
                                .frame(width: 22, height: 16)
                        } else if isCurrent {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(0.45))
                                .frame(width: 52, height: 52)
                            Image(systemName: player.isPlaying ? "waveform" : "play.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(Theme.titleMedium)
                        .foregroundColor(isCurrent && !searchPlayingStyle ? .white : Theme.onBackground.opacity(0.92))
                        .lineLimit(1)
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
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .onTapGesture {}
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 4)
            .background(
                // The active row's accent wash, at the Android's 14% alpha.
                RoundedRectangle(cornerRadius: 0)
                    .fill(isCurrent && !searchPlayingStyle ? Theme.accentRed.opacity(0.14) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The row's long-press/overflow menu — the actions the Android song menu
/// carries. Shared by SongRow and the player's song sheet.
struct SongMenuContent: View {
    let song: Song
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore

    var body: some View {
        Button {
            player.playNext(song)
        } label: {
            Label("Play next", systemImage: "text.line.first.and.arrowtriangle.forward")
        }
        Button {
            player.enqueue(song)
        } label: {
            Label("Add to queue", systemImage: "text.line.last.and.arrowtriangle.forward")
        }
        Button {
            library.toggleFavorite(song)
        } label: {
            Label(
                library.isFavorite(song) ? "Remove from favorites" : "Add to favorites",
                systemImage: library.isFavorite(song) ? "star.slash" : "star"
            )
        }
        AddToPlaylistMenu(song: song)
        if let url = song.thumbnailUrl, let artworkURL = URL(string: url) {
            Divider()
            Button {
                Task { await MusicService.shared.saveArtworkToPhotos(url: artworkURL) }
            } label: {
                Label("Save artwork", systemImage: "square.and.arrow.down")
            }
        }
    }
}

// MARK: - Add-to-playlist menu

struct AddToPlaylistMenu: View {
    let song: Song
    @EnvironmentObject var library: LibraryStore
    @State private var showingCreate = false
    @State private var newName = ""

    var body: some View {
        Menu {
            ForEach(library.playlists) { playlist in
                Button {
                    library.addToPlaylist(song, playlistId: playlist.id)
                } label: {
                    Label(playlist.name, systemImage: "music.note.list")
                }
            }
            Button {
                showingCreate = true
            } label: {
                Label("New playlist…", systemImage: "plus")
            }
        } label: {
            Label("Add to playlist", systemImage: "music.note.list")
        }
        .alert("New playlist", isPresented: $showingCreate) {
            TextField("Name", text: $newName)
            Button("Create") {
                if let playlist = library.createPlaylist(named: newName) {
                    library.addToPlaylist(song, playlistId: playlist.id)
                }
                newName = ""
            }
            Button("Cancel", role: .cancel) { newName = "" }
        }
    }
}

// MARK: - Mini equalizer

/// The animated bars shown on the playing row — SearchPlayingBars on Android.
struct MiniEqualizer: View {
    var playing: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !playing)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let barCount = 4
                let barWidth = size.width / CGFloat(barCount) * 0.55
                let gap = size.width / CGFloat(barCount)
                for i in 0..<barCount {
                    let phase = t * 2.4 + Double(i) * 0.9
                    let height = playing
                        ? size.height * (0.3 + 0.7 * abs(sin(phase)))
                        : size.height * 0.22
                    let x = CGFloat(i) * gap + (gap - barWidth) / 2
                    let rect = CGRect(
                        x: x,
                        y: (size.height - height) / 2,
                        width: barWidth,
                        height: height
                    )
                    let path = RoundedRectangle(cornerRadius: barWidth / 2).path(in: rect)
                    context.fill(path, with: .color(.white.opacity(0.95)))
                }
            }
        }
    }
}

// MARK: - Pill segmented control

/// The filter chip row under the search field — PillSegmentedControl on
/// Android: a horizontally scrolling row of capsules, the selected one white
/// with black text, sliding between positions with a matched-geometry pill.
struct PillSegmentedControl<Option: Hashable>: View {
    struct Choice: Identifiable {
        let value: Option
        let label: String
        var id: Option { value }
    }

    let options: [Choice]
    @Binding var selection: Option

    init(options: [(value: Option, label: String)], selection: Binding<Option>) {
        self.options = options.map { Choice(value: $0.value, label: $0.label) }
        self._selection = selection
    }

    @Namespace private var pillNamespace

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options) { option in
                    let selected = option.value == selection
                    Button {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                            selection = option.value
                        }
                    } label: {
                        Text(option.label)
                            .font(.system(size: 13, weight: selected ? .semibold : .medium))
                            .foregroundColor(selected ? .black : .white.opacity(0.85))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background {
                                if selected {
                                    Capsule(style: .continuous)
                                        .fill(Color.white)
                                        .matchedGeometryEffect(id: "pill", in: pillNamespace)
                                } else {
                                    Capsule(style: .continuous)
                                        .fill(Theme.surfaceVariant)
                                }
                            }
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(.horizontal, Theme.gutter)
        }
    }
}

// MARK: - Section header

/// A shelf's heading — SectionHeader on Android: titleMedium title, the
/// grey strapline under it, "Show all" in the accent when there is one.
struct SectionHeader: View {
    let title: String
    var subtitle: String = ""
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(localizedShelfTitle(title))
                    .font(Theme.titleMedium)
                    .foregroundColor(Theme.onBackground)
                    .lineLimit(2)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Theme.bodyMedium)
                        .foregroundColor(Theme.onSurfaceVariant)
                        .lineLimit(1)
                }
            }
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(Theme.titleSmall)
                        .foregroundColor(.white)
                }
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 10)
    }
}

/// The shelf titles the Android app localizes, kept in their English forms
/// as sharedUi's strings.xml carries them.
func localizedShelfTitle(_ title: String) -> String {
    let trimmed = title.trimmingCharacters(in: .whitespaces)
    let known = ["Recents", "Recently played", "Top Picks for You", "Forgotten favourites",
                 "Mixed for you", "New releases", "Moods and genres", "From your library",
                 "Recommended music today", "Suggested artists", "Related to your listening",
                 "Listen again", "Your liked music", "Liked music", "Artists", "Albums"]
    if known.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
        return trimmed
    }
    return trimmed
}

// MARK: - Message state

/// MessageState on Android: a centred grey message with an optional action.
struct MessageStateView: View {
    let message: String
    var actionLabel: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 16) {
            Text(message)
                .font(Theme.body)
                .foregroundColor(Theme.onSurfaceVariant)
                .multilineTextAlignment(.center)
            if let actionLabel, let action {
                Button(action: action) {
                    Text(actionLabel)
                        .font(Theme.titleMedium)
                        .foregroundColor(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Theme.surfaceVariant))
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(.horizontal, Theme.gutter + 6)
        .padding(.vertical, 48)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Browse row

/// An album / artist / playlist hit — BrowseRow on Android: 52pt artwork
/// (round for an artist), titleMedium title, bodyMedium subtitle, and the
/// type's glyph at the end.
struct BrowseRow: View {
    let item: BrowseItem
    let action: () -> Void

    @EnvironmentObject var player: PlayerEngine

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                if item.type == .artist {
                    AsyncArtwork(urlString: item.thumbnailUrl, cornerRadius: 26)
                        .frame(width: 52, height: 52)
                } else {
                    AsyncArtwork(urlString: item.thumbnailUrl, cornerRadius: 8)
                        .frame(width: 52, height: 52)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(Theme.titleMedium)
                        .foregroundColor(Theme.onBackground)
                        .lineLimit(1)
                    Text(item.subtitle.isEmpty ? typeLabel : item.subtitle)
                        .font(Theme.bodyMedium)
                        .foregroundColor(Theme.onSurfaceVariant)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: iconName)
                    .font(.system(size: 14))
                    .foregroundColor(Theme.onSurfaceVariant)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.vertical, 5)
        }
        .buttonStyle(.plain)
    }

    private var iconName: String {
        switch item.type {
        case .artist: return "person.crop.circle"
        case .album: return "square.stack"
        case .playlist: return "music.note.list"
        default: return "music.note"
        }
    }

    private var typeLabel: String {
        switch item.type {
        case .artist: return "Artist"
        case .album: return "Album"
        case .playlist: return "Playlist"
        default: return "Music"
        }
    }
}
