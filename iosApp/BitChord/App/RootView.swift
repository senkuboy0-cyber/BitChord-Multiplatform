import SwiftUI
import BitChordShared

enum AppTab: String, CaseIterable {
    case home, explore, search, library, settings

    var title: String {
        switch self {
        case .home: return "Listen Now"
        case .explore: return "Explore"
        case .search: return "Search"
        case .library: return "Library"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .home: return "play.square.stack"
        case .explore: return "square.grid.2x2"
        case .search: return "magnifyingglass"
        case .library: return "music.note.list"
        case .settings: return "gearshape"
        }
    }
}

/// The root: screen content behind a floating glass tab bar, a mini player
/// pill, and a full-screen player that expands out of it with a shared-element
/// artwork flight — the same structure as the Android app's dock.
struct RootView: View {
    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var settings: AppSettings
    @State private var selectedTab: AppTab = .home
    @State private var showPlayer = false
    @Namespace private var playerNamespace

    var body: some View {
        ZStack(alignment: .bottom) {
            AmbientBackdrop(
                colors: player.currentSong == nil ? Theme.defaultAmbient : player.ambientColors,
                reduceMotion: settings.reduceMotion
            )

            screenContainer
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Color.clear.frame(height: 0)
                }
                .padding(.bottom, contentBottomPadding)

            VStack(spacing: 10) {
                if player.currentSong != nil {
                    MiniPlayerView(namespace: playerNamespace, expanded: $showPlayer)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                GlassTabBar(selectedTab: $selectedTab)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)

            if showPlayer {
                NowPlayingView(namespace: playerNamespace, isPresented: $showPlayer)
                    .zIndex(10)
                    .transition(playerOpacityTransition)
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background(Color.black.ignoresSafeArea())
        .animation(Theme.quickSpring, value: player.currentSong != nil)
    }

    private var playerOpacityTransition: AnyTransition {
        settings.reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: 0.96, anchor: .bottom))
    }

    private var contentBottomPadding: CGFloat {
        (player.currentSong != nil ? 148 : 92)
    }

    @ViewBuilder
    private var screenContainer: some View {
        ZStack {
            switch selectedTab {
            case .home: HomeView()
            case .explore: ExploreView()
            case .search: SearchView()
            case .library: LibraryView()
            case .settings: SettingsView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Glass tab bar

/// The floating frosted tab pill. Mirrors the Android FloatingBottomBar:
/// five items, a lit selection, springy presses, and a scroll-to-top on
/// re-tap (wired through the tab's title tap).
struct GlassTabBar: View {
    @Binding var selectedTab: AppTab
    @Namespace private var selectionNamespace

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let selected = tab == selectedTab
                Button {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) {
                        selectedTab = tab
                    }
                    UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 17, weight: .semibold))
                            .symbolRenderingMode(.hierarchical)
                        Text(tab.title)
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .foregroundColor(selected ? .white : Theme.onSurfaceVariant)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if selected {
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.12))
                                .matchedGeometryEffect(id: "tabSelection", in: selectionNamespace)
                        }
                    }
                }
                .buttonStyle(.pressable)
            }
        }
        .glass(cornerRadius: 26)
    }
}

// MARK: - Mini player

/// The frosted mini-player pill: artwork (shared-element with the full
/// player), title/artist, buffering spinner, play/pause and next.
struct MiniPlayerView: View {
    let namespace: Namespace.ID
    @Binding var expanded: Bool

    @EnvironmentObject var player: PlayerEngine

    var body: some View {
        Button {
            withAnimation(Theme.playerSpring) { expanded = true }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    if player.videoMode, player.isPlaying {
                        VideoContainer(cornerRadius: 8)
                            .frame(width: 46, height: 46)
                    } else {
                        AsyncArtwork(urlString: player.currentSong?.thumbnailUrl, cornerRadius: 8)
                            .frame(width: 46, height: 46)
                    }
                }
                .matchedGeometryEffect(id: "playerArtwork", in: namespace, isSource: !expanded)

                VStack(alignment: .leading, spacing: 2) {
                    Text(player.currentSong?.title ?? "")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(player.currentSong?.artist ?? "")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.onSurfaceVariant)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)

                if player.isBusy {
                    ProgressView()
                        .tint(.white)
                        .frame(width: 38, height: 38)
                } else {
                    Button {
                        player.togglePlayPause()
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 38, height: 38)
                    }
                    .buttonStyle(.pressable)
                }

                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.pressable)
            }
            .padding(.leading, 8)
            .padding(.trailing, 4)
            .padding(.vertical, 7)
            .glass(cornerRadius: 24, tint: player.ambientColors.count > 2 ? player.ambientColors[2] : nil)
        }
        .buttonStyle(.plain)
    }
}
