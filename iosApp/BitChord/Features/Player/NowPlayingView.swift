import SwiftUI
import BitChordShared

/// The full-screen now-playing experience, rewritten from the Android
/// app's `NowPlayingScreen`: ambient artwork-driven backdrop, shared-element
/// artwork, marquee title row with like + menu, the lyric strip, a thin
/// scrubber, the transport row, and the bottom action row (lyrics / capsule /
/// queue). Drag down (or tap the strip) to dismiss back into the mini player.
struct NowPlayingView: View {
    let namespace: Namespace.ID
    @Binding var isPresented: Bool

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var settings: AppSettings

    @State private var dragOffset: CGFloat = 0
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0
    @State private var showQueue = false
    @State private var showLyricsFull = false
    @State private var showSongMenu = false
    @State private var showSpeedMenu = false

    private let maxDrag: CGFloat = 260

    var body: some View {
        ZStack(alignment: .top) {
            AmbientBackdrop(colors: player.ambientColors, reduceMotion: settings.reduceMotion)

            GeometryReader { geo in
                let side = geo.size.width - 56
                VStack(spacing: 0) {
                    dismissStrip
                    artworkSection(side: side)
                        .padding(.top, 8)
                    titleRow
                        .padding(.horizontal, 24)
                        .padding(.top, 22)
                    lyricStrip
                        .padding(.top, 14)
                    scrubber
                        .padding(.top, 6)
                    transportRow
                        .padding(.top, 10)
                    actionRow
                        .padding(.top, 18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }

            if showLyricsFull {
                LyricsPanel(isPresented: $showLyricsFull)
                    .zIndex(5)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .offset(y: max(0, dragOffset))
        .scaleEffect(dragScale, anchor: .top)
        .opacity(dragOpacity)
        .simultaneousGesture(dragGesture)
        .overlay(alignment: .bottom) {
            if showQueue {
                QueueSheet(isPresented: $showQueue)
                    .zIndex(6)
                    .transition(.move(edge: .bottom))
            }
        }
        .sheet(isPresented: $showSongMenu) {
            SongMenuSheet(song: player.currentSong)
                .presentationDetents([.medium])
        }
        .animation(.spring(response: 0.35, dampingFraction: 1.0), value: showQueue)
        .animation(.spring(response: 0.35, dampingFraction: 1.0), value: showLyricsFull)
    }

    private var dragScale: CGFloat {
        1 - min(0.12, max(0, dragOffset) / maxDrag * 0.12)
    }

    private var dragOpacity: CGFloat {
        1 - min(0.5, max(0, dragOffset) / maxDrag * 0.5)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard value.translation.height > 0 else { return }
                dragOffset = value.translation.height
            }
            .onEnded { value in
                let velocity = value.predictedEndTranslation.height - value.translation.height
                if value.translation.height > maxDrag * 0.35 || velocity > 500 {
                    dismiss()
                } else {
                    withAnimation(Theme.quickSpring) { dragOffset = 0 }
                }
            }
    }

    private func dismiss() {
        withAnimation(Theme.playerSpring) {
            dragOffset = 0
            isPresented = false
        }
    }

    // MARK: - Sections

    private var dismissStrip: some View {
        Capsule()
            .fill(Color.white.opacity(0.32))
            .frame(width: 38, height: 5)
            .padding(.top, 10)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { dismiss() }
    }

    /// The artwork sleeve — square, or the music video itself in video mode.
    @ViewBuilder
    private func artworkSection(side: CGFloat) -> some View {
        ZStack {
            if player.videoMode {
                VideoContainer(cornerRadius: 20) {}
                    .frame(width: side, height: side * 0.5625)
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        videoBadge
                    }
                }
                .frame(width: side, height: side * 0.5625)
            } else {
                artworkImage
                    .frame(width: side, height: side)
                if player.isResolving {
                    VStack {
                        Spacer()
                        HStack {
                            ProgressView()
                                .tint(.white)
                                .padding(10)
                                .glass(cornerRadius: 14)
                            Spacer()
                        }
                    }
                    .frame(width: side, height: side, alignment: .bottomLeading)
                }
            }
        }
        .frame(width: player.videoMode ? nil : side, height: nil)
        .shadow(color: .black.opacity(0.5), radius: 28, y: 14)
    }

    private var artworkImage: some View {
        Group {
            if let image = player.artworkImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Rectangle().fill(Theme.surfaceVariant)
                    Image(systemName: "music.note")
                        .font(.system(size: 46, weight: .medium))
                        .foregroundColor(Theme.onSurfaceVariant)
                }
                .shimmer()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .matchedGeometryEffect(id: "playerArtwork", in: namespace, isSource: !isPresented)
        .onTapGesture {
            withAnimation(Theme.quickSpring) {
                if player.videoMode {
                    showLyricsFull.toggle()
                } else {
                    player.toggleVideoMode()
                }
            }
        }
        .contextMenu {
            Button {
                player.toggleVideoMode()
            } label: {
                Label(
                    player.videoMode ? "Switch to audio" : "Switch to video",
                    systemImage: player.videoMode ? "waveform" : "play.rectangle"
                )
            }
        }
    }

    private var videoBadge: some View {
        Button {
            withAnimation(Theme.quickSpring) { player.toggleVideoMode() }
        } label: {
            Label("Video", systemImage: "play.rectangle")
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .glass(cornerRadius: 13)
        }
        .buttonStyle(.pressable)
        .padding(10)
    }

    private var titleRow: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                MarqueeText(
                    text: player.currentSong?.title ?? "",
                    font: .system(size: 21, weight: .bold)
                )
                .frame(height: 26)
                Text(player.currentSong?.artist ?? "")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer(minLength: 8)

            Button {
                if let song = player.currentSong {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    library.toggleFavorite(song)
                }
            } label: {
                Image(systemName: library.isFavorite(player.currentSong) ? "star.fill" : "star")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(library.isFavorite(player.currentSong) ? settings.accentColor : .white)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.pressable)

            Button {
                showSongMenu = true
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 42, height: 42)
            }
            .buttonStyle(.pressable)
        }
    }

    /// The one fixed-height line above the scrubber showing the sung lyric.
    @ViewBuilder
    private var lyricStrip: some View {
        if settings.showLyricStrip {
            Group {
                if let line = player.currentLyricLine {
                    Button {
                        withAnimation(Theme.playerSpring) { showLyricsFull = true }
                    } label: {
                        Text(line.text)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.white.opacity(0.92))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                } else if player.isLoadingLyrics {
                    Text("Finding the words…")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.4))
                        .shimmer()
                } else {
                    Text("Lyrics not available")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.4))
                }
            }
            .frame(height: 24)
        }
    }

    private var scrubber: some View {
        ThinSlider(
            value: Binding(
                get: { scrubbing ? scrubValue : player.positionMs },
                set: { scrubValue = $0 }
            ),
            in: 0...max(player.durationMs, 1),
            onEditingChanged: { editing in
                if editing {
                    scrubValue = player.positionMs
                    scrubbing = true
                } else {
                    player.seek(to: scrubValue)
                    scrubbing = false
                }
            }
        ) {
            HStack {
                Text(formatMs(scrubbing ? scrubValue : player.positionMs))
                Spacer()
                Text(player.currentStreamQuality)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                Spacer()
                Text("-" + formatMs(max(0, player.durationMs - (scrubbing ? scrubValue : player.positionMs))))
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundColor(.white.opacity(0.55))
        }
        .padding(.horizontal, 28)
    }

    private var transportRow: some View {
        HStack(spacing: 52) {
            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.white)
            }
            .buttonStyle(.pressable)

            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                withAnimation(Theme.quickSpring) { player.togglePlayPause() }
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 74, height: 74)
                        .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(.black)
                        .scaleEffect(player.isPlaying ? 1.0 : 1.06)
                        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: player.isPlaying)
                }
            }
            .buttonStyle(.pressable)

            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.white)
            }
            .buttonStyle(.pressable)
        }
    }

    /// Lyrics quote / capsule (shuffle-repeat-rate) / queue — the Android
    /// app's PlayerActionRow, with the capsule swap animation.
    private var actionRow: some View {
        HStack(spacing: 60) {
            Button {
                withAnimation(Theme.playerSpring) { showLyricsFull.toggle() }
            } label: {
                Image(systemName: "quote.bubble")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
            }
            .buttonStyle(.pressable)

            actionCapsule

            Button {
                withAnimation(Theme.playerSpring) { showQueue.toggle() }
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
            }
            .buttonStyle(.pressable)
        }
        .padding(.bottom, 24)
    }

    @ViewBuilder
    private var actionCapsule: some View {
        HStack(spacing: 4) {
            capsuleButton(icon: "shuffle", active: player.shuffle) {
                player.toggleShuffle()
            }
            capsuleButton(
                icon: player.repeatMode == .ONE ? "repeat.1" : "repeat",
                active: player.repeatMode != .OFF
            ) {
                player.cycleRepeat()
            }
            capsuleButton(icon: speedIcon, active: player.playbackRate != 1.0) {
                showSpeedMenu = true
            }
        }
        .glass(cornerRadius: 22)
        .confirmationDialog("Playback speed", isPresented: $showSpeedMenu, titleVisibility: .visible) {
            ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                Button(String(format: "%.2g×", rate)) {
                    player.setRate(Float(rate))
                }
            }
        }
    }

    private var speedIcon: String {
        player.playbackRate == 1.0 ? "gauge.with.needle" : "hare"
    }

    private func capsuleButton(icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(active ? settings.accentColor : .white.opacity(0.8))
                .frame(width: 46, height: 40)
        }
        .buttonStyle(.pressable)
    }

    private func formatMs(_ ms: Double) -> String {
        let total = Int(max(0, ms) / 1000)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Thin slider

/// The hairline scrubber from the Android player: a 4pt track, a glowing
/// thumb, and a subtle scale-up while dragging.
struct ThinSlider<Label: View>: View {
    @Binding var value: Double
    var range: ClosedRange<Double>
    var onEditingChanged: (Bool) -> Void
    @ViewBuilder var label: () -> Label

    @State private var isDragging = false

    init(
        value: Binding<Double>,
        in range: ClosedRange<Double>,
        onEditingChanged: @escaping (Bool) -> Void,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self._value = value
        self.range = range
        self.onEditingChanged = onEditingChanged
        self.label = label
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let width = geo.size.width
                let progress = range.upperBound > range.lowerBound
                    ? CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
                    : 0
                let clamped = min(max(progress, 0), 1)
                let thumbX = clamped * width

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                        .frame(height: 4)
                    Capsule()
                        .fill(Color.white)
                        .frame(width: max(4, thumbX), height: 4)
                    Circle()
                        .fill(Color.white)
                        .frame(width: isDragging ? 16 : 10, height: isDragging ? 16 : 10)
                        .shadow(color: .white.opacity(0.6), radius: isDragging ? 8 : 4)
                        .offset(x: thumbX - (isDragging ? 8 : 5))
                        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isDragging)
                }
                .frame(height: 20)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            if !isDragging {
                                isDragging = true
                                onEditingChanged(true)
                            }
                            let fraction = min(max(gesture.location.x / width, 0), 1)
                            value = range.lowerBound + Double(fraction) * (range.upperBound - range.lowerBound)
                        }
                        .onEnded { _ in
                            isDragging = false
                            onEditingChanged(false)
                        }
                )
            }
            .frame(height: 20)
            label()
        }
    }
}
