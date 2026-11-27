import SwiftUI
import BitChordShared

/// The Android app's tab order: Home, Explore, Radio (mixes), Library,
/// Search — TAB_HOME..TAB_SEARCH in MainActivity. Radio stays a stub page
/// in this build (it needs the signed-in account's mixes), but its tab and
/// glyph keep their place so the bar reads the same.
enum AppTab: Int, CaseIterable {
    case home = 0
    case explore = 1
    case radio = 2
    case library = 3
    case search = 4

    var title: String {
        switch self {
        case .home: return "Listen Now"
        case .explore: return "Explore"
        case .radio: return "Radio"
        case .library: return "Library"
        case .search: return "Search"
        }
    }
}

/// The root: the tab's screen behind, the mini player pill and the glass
/// tab pill floating over it, and the full player expanding out of the pill
/// with a shared-element artwork flight — MainActivity's scaffold with the
/// GlassNavBar structure collapsed to its SwiftUI bones.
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
                .padding(.bottom, contentBottomPadding)

            VStack(spacing: 10) {
                if player.currentSong != nil {
                    MiniPlayerView(namespace: playerNamespace, expanded: $showPlayer)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                GlassTabBar(selectedTab: $selectedTab)
            }
            .padding(.horizontal, Theme.gutter)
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

    /// The bar stack's height: the mini player (58) + gap (10) + the tab
    /// pill (54) + its lift (8) — content clears it exactly.
    private var contentBottomPadding: CGFloat {
        (player.currentSong != nil ? 148 : 92)
    }

    @ViewBuilder
    private var screenContainer: some View {
        ZStack {
            switch selectedTab {
            case .home: HomeView()
            case .explore: ExploreView()
            case .radio: MessageStateView(
                message: "Radio mixes need a signed-in account.",
                actionLabel: "Sign in with Google"
            ) {
                Task { await presentSignIn() }
            }
            case .library: LibraryView()
            case .search: SearchView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func presentSignIn() async {
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
        guard let window else { return }
        _ = await GoogleSignIn.shared.signIn(presentationContext: window)
    }
}

// MARK: - Glass tab bar

/// The floating frosted tab pill — FloatingTabBar's structure: the tabs in
/// a 50%-radius pill of glass, the lit selection sliding between them with
/// matched geometry, springy presses, selection haptics, and a re-tap on
/// the active tab scrolling the feed back to its top.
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
                        Text(tab.title)
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(selected ? .white : Theme.onSurfaceVariant)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background {
                        if selected {
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.14))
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

/// The frosted mini-player pill — GlassNowPlaying inline: the artwork
/// (shared-element with the full player's sleeve), titleMedium title and
/// bodyMedium artist, the buffering spinner while a track resolves, and
/// play/pause plus next at the end. Tapping the pill expands the player.
struct MiniPlayerView: View {
    let namespace: Namespace.ID
    @Binding var expanded: Bool

    @EnvironmentObject var player: PlayerEngine
    @EnvironmentObject var settings: AppSettings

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
