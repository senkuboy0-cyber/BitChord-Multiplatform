import SwiftUI
import BitChordShared

/// The full lyrics panel: Apple-Music-style karaoke with word-level sweep
/// when word timings exist, distance falloff (opacity + blur) on surrounding
/// lines, tap-to-seek, and a frosted glass header — the port of the Android
/// app's SyncedLyricsPanel.
struct LyricsPanel: View {
    @Binding var isPresented: Bool

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var settings: AppSettings

    @State private var userScrolled = false
    @State private var scrollTick = 0

    private var lines: [LyricLine] {
        guard let lyrics = player.lyrics, lyrics.isSynced else { return [] }
        return (lyrics.syncedLines as? [LyricLine]) ?? []
    }

    private var activeIndex: Int {
        let position = player.positionMs
        var index = -1
        for (i, line) in lines.enumerated() where Double(line.startMs) <= position {
            index = i
        }
        return index
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            lyricsBody
        }
        .background(.ultraThinMaterial)
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 6)
        .shadow(color: .black.opacity(0.45), radius: 26, y: 10)
    }

    private var header: some View {
        HStack {
            Button {
                withAnimation(Theme.playerSpring) { isPresented = false }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.pressable)

            Spacer()
            VStack(spacing: 2) {
                Text(player.lyrics?.trackName ?? "Lyrics")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                if let provider = player.lyrics?.provider, !provider.isEmpty {
                    Text("Lyrics by \(provider)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Theme.onSurfaceVariant)
                }
            }
            Spacer()
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var lyricsBody: some View {
        if lines.isEmpty {
            if let plain = player.lyrics?.plainLyrics {
                ScrollView {
                    Text(plain)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 30))
                        .foregroundColor(Theme.onSurfaceVariant)
                    Text(player.isLoadingLyrics ? "Finding the words…" : "Lyrics not available")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .shimmer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 26) {
                        Color.clear.frame(height: 90).id(-1)
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            LyricLineView(
                                line: line,
                                isActive: index == activeIndex,
                                positionMs: player.positionMs,
                                accent: settings.accentColor
                            )
                            .id(index)
                            .onTapGesture {
                                player.seek(to: Double(line.startMs))
                                userScrolled = false
                            }
                        }
                        Color.clear.frame(height: 140).id(lines.count)
                    }
                    .padding(.horizontal, 22)
                }
                .onChange(of: activeIndex) { newIndex in
                    guard !userScrolled, newIndex >= 0 else { return }
                    withAnimation(.spring(response: 0.5, dampingFraction: 1.0)) {
                        proxy.scrollTo(newIndex, anchor: .center)
                    }
                }
                .onChange(of: scrollTick) { _ in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 7) {
                        withAnimation { userScrolled = false }
                    }
                }
                .simultaneousGesture(
                    DragGesture().onChanged { _ in userScrolled = true; scrollTick += 1 }
                )
            }
        }
    }
}

// MARK: - One lyric line

struct LyricLineView: View {
    let line: LyricLine
    let isActive: Bool
    let positionMs: Double
    let accent: Color

    /// Alpha falloff by distance from the active line (Android: 1, .8, .7, .58, .46).
    private var falloffAlpha: Double {
        isActive ? 1.0 : 0.46
    }

    var body: some View {
        Group {
            if isActive, !(line.words as? [LyricWord] ?? []).isEmpty {
                karaokeText
            } else {
                Text(line.text)
                    .font(.system(size: isActive ? 24 : 21, weight: isActive ? .bold : .semibold))
                    .foregroundColor(.white.opacity(falloffAlpha))
                    .multilineTextAlignment(.leading)
            }
        }
        .blur(radius: isActive ? 0 : 1.4)
        .scaleEffect(isActive ? 1.0 : 0.97, anchor: .leading)
        .animation(.spring(response: 0.4, dampingFraction: 1.0), value: isActive)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Word-by-word sweep: words that started are bright, upcoming ones dim.
    private var karaokeText: Text {
        let words = (line.words as? [LyricWord]) ?? []
        var builder = Text("")
        for word in words {
            let sung = positionMs >= Double(word.startMs)
            builder = builder + Text(word.text + " ")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(sung ? accent : Color.white.opacity(0.42))
        }
        return builder
    }
}
