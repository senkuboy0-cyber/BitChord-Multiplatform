import SwiftUI
import BitChordShared

// MARK: - Artwork

/// Async artwork with a shimmering placeholder, rounded to a continuous corner.
struct AsyncArtwork: View {
    let urlString: String?
    var cornerRadius: CGFloat = 10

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
                        .font(.system(size: 22, weight: .medium))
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

// MARK: - Skeleton row

struct SkeletonRow: View {
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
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
        .shimmer()
    }
}

// MARK: - Song row

/// The standard track row: artwork, title/artist, playing indicator,
/// duration and a context menu matching the Android app's song menu.
struct SongRow: View {
    let song: Song
    var context: [Song] = []
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore

    var isCurrent: Bool { player.currentSong?.videoId == song.videoId }

    var body: some View {
        Button {
            player.play(song, context: context.isEmpty ? nil : context)
        } label: {
            HStack(spacing: 12) {
                ZStack(alignment: .center) {
                    AsyncArtwork(urlString: song.thumbnailUrl, cornerRadius: 8)
                        .frame(width: 52, height: 52)
                    if isCurrent {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(0.45))
                            .frame(width: 52, height: 52)
                        MiniEqualizer(playing: player.isPlaying)
                            .frame(width: 22, height: 16)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(song.title)
                        .font(.system(size: 15, weight: isCurrent ? .semibold : .medium))
                        .foregroundColor(isCurrent ? .white : .white.opacity(0.92))
                        .lineLimit(1)
                    Text(song.artist)
                        .font(.system(size: 13))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .lineLimit(1)
                }
                Spacer()
                if let duration = song.durationText, !duration.isEmpty {
                    Text(duration)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundColor(Theme.onSurfaceVariant)
                }
                Menu {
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
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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

/// The animated bars shown on the playing row — mirrors the Android app's
/// now-playing indicator.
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

/// The filter chip row under the search field (All / Songs / Videos / …),
/// matching the Android app's `PillSegmentedControl`.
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
                                        .fill(.ultraThinMaterial)
                                }
                            }
                    }
                    .buttonStyle(.pressable)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.white)
            Spacer()
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(Theme.onSurfaceVariant)
                }
            }
        }
        .padding(.horizontal, 16)
    }
}
