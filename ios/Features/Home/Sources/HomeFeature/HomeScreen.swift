import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// The Home tab's root (Android's `HomeTab`). Entry point the app target routes to; keep this
/// initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug, see `HomeDebug`): `home.topOfTheWeek`, `home.gamesToBeat` select
/// that catalogue segment; `home.loading`, `home.noHero`, `home.catalogueError`,
/// `home.catalogueEmpty`, `home.friends` (two friends in a game) show that state;
/// `home.scrolled` opens scrolled to the catalogue (`-HydraScrollY <points>` scrolls elsewhere);
/// `home.reselect` scrolls there, then reselects the tab; `home.add` taps the first card's "+"
/// (with `-HydraSignedOut YES`, the sign-in prompt); `home.addFailed` shows the failed-add toast;
/// `home.searchZoom`, `home.avatarZoom` open Search or your profile as that toolbar button does
/// (zooming out of it); `home.pushBack` pushes a stand-in over Home and pops it.
public struct HomeScreen: View {
    @State private var model: HomeViewModel

    @Environment(\.account) private var account
    @Environment(\.toast) private var toast
    @Environment(\.signInSnackbar) private var promptSignIn
    /// Android's `notificationsBadge`, which the app shell hands Home (and refreshes on foreground).
    @Environment(\.notificationsBadge) private var notificationsBadge
    #if DEBUG
    @State private var debug = HomeDebug.launchArgument
    @Environment(\.tabReselect) private var tabReselect
    #endif

    public init(dependencies: HydraDependencies) {
        _model = State(initialValue: HomeViewModel(
            catalogueRepository: dependencies.catalogue,
            libraryRepository: dependencies.library,
            friendsRepository: dependencies.friends,
            profileRepository: dependencies.profile
        ))
    }

    public var body: some View {
        content
            .task { await model.start() }
    }

    @ViewBuilder private var content: some View {
        #if DEBUG
        HomeContent(
            uiState: debug.state(model.uiState),
            notificationsBadge: notificationsBadge,
            onCategorySelect: model.selectCategory,
            onRetry: model.retry,
            onAddToLibrary: addToLibrary,
            loadCardStats: { [model] gameId in try await model.cardStats(gameId: gameId) },
            debug: debug
        )
        .environment(\.tabReselect, debug.reselect(tabReselect))
        .task { await debug.run(model: model, addToLibrary: addToLibrary, showAddResult: showAddResult) }
        #else
        HomeContent(
            uiState: model.uiState,
            notificationsBadge: notificationsBadge,
            onCategorySelect: model.selectCategory,
            onRetry: model.retry,
            onAddToLibrary: addToLibrary,
            loadCardStats: { [model] gameId in try await model.cardStats(gameId: gameId) }
        )
        #endif
    }

    private func addToLibrary(_ game: Game) {
        guard account.signedIn else {
            promptSignIn("Sign in to add games to your library")
            return
        }
        Task {
            guard let added = try? await model.addToLibrary(game) else { return }
            showAddResult(game, added)
        }
    }

    private func showAddResult(_ game: Game, _ added: Bool) {
        toast(added
            ? Toast("Added \(game.title) to your library", style: .success)
            : Toast("Couldn't add \(game.title) to your library. Try again.", style: .failure))
    }
}

/// Home's layout for a `HomeUiState`: the featured hero under the glass top bar, recently played,
/// friends playing now, then the catalogue.
struct HomeContent: View {
    let uiState: HomeUiState
    let notificationsBadge: Int
    var onCategorySelect: @MainActor (CatalogueCategory) -> Void = { _ in }
    var onRetry: @MainActor () -> Void = {}
    var onAddToLibrary: @MainActor (Game) -> Void = { _ in }
    var loadCardStats: @MainActor (String) async throws -> GameStats? = { _ in nil }
    #if DEBUG
    var debug: HomeDebug?
    @State private var debugZoom: String?
    #endif

    @State private var heroScroll = HeroScrollModel()
    @State private var position = ScrollPosition(edge: .top)
    @State private var recentPager = RowPagerState()
    @State private var friendsPager = RowPagerState()

    @Environment(\.navigate) private var navigate
    @Environment(\.selectTab) private var selectTab
    @Environment(\.account) private var account
    @Environment(\.sharedTransitionNamespace) private var namespace

    var body: some View {
        GeometryReader { proxy in
            let barHeight = proxy.safeAreaInsets.top
            let width = proxy.size.width
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    top(barHeight: barHeight)
                    recentlyPlayed(width: width)
                    friendsPlaying(width: width)
                    catalogue
                }
                .padding(.bottom, 24)
            }
            // The hero runs under the status bar and the glass top bar.
            .ignoresSafeArea(edges: .top)
            .scrollPosition($position)
            .trackHeroBar($heroScroll.bar)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollToTopOnTabReselect($position)
        }
        .background(HydraColors.background)
        .navigationTitle("Hydra")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar { toolbar }
        #if DEBUG
        .modifier(HomeDebugContent(debug: debug, me: uiState.me, position: $position, zoom: $debugZoom))
        #endif
    }

    // MARK: Top bar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            HydraLogoShape()
                .fill(HydraColors.muted)
                .frame(width: 34, height: 30)
                .accessibilityElement()
                .accessibilityLabel("Hydra")
                .accessibilityAddTraits(.isImage)
        }
        .sharedBackgroundVisibility(.hidden)

        // Toolbar buttons zoom from the item itself (iOS 26), not from a view inside it: the bar
        // draws its own button, so a view-level source would never be found.
        ToolbarItem(placement: .topBarTrailing) {
            Button("Search games", systemImage: "magnifyingglass") { navigate(.search) }
        }
        .zoomSource(SharedTransitionID.searchHeader, in: namespace)
        if uiState.me != nil, account.signedIn {
            ToolbarItem(placement: .topBarTrailing) {
                Button(notificationsLabel(unread: notificationsBadge), systemImage: "bell") { navigate(.notifications) }
                    .badge(min(notificationsBadge, CountBadge.max))
            }
        }

        if let me = uiState.me {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    navigate(profileRoute(me))
                } label: {
                    UserAvatar(user: me, size: 32, cornerRadius: 16)
                }
                .accessibilityLabel("Your profile")
            }
            .zoomSource(SharedTransitionID.avatar(me.id), in: namespace)
        }
    }

    // MARK: Sections

    @ViewBuilder
    private func top(barHeight: CGFloat) -> some View {
        if let featured = uiState.featured {
            FeaturedHero(game: featured, scroll: heroScroll, barHeight: barHeight) {
                navigate(.game(gameId: featured.id))
            }
        } else if uiState.featuredLoading {
            FeaturedHeroPlaceholder(scroll: heroScroll)
        } else {
            // Featured is optional: on error or when nothing is featured, the page starts under the bar.
            Color.clear.frame(height: barHeight)
        }
    }

    @ViewBuilder
    private func recentlyPlayed(width: CGFloat) -> some View {
        if !uiState.recentlyPlayed.isEmpty {
            let wide = width >= AdaptiveLayout.wideLayoutMinWidth
            let cardWidth = AdaptiveLayout.rowItemWidth(
                rowWidth: width, compactWidth: HomeRowMetrics.recentCardWidth, minWidth: AdaptiveLayout.minCoverWidth,
                edgePadding: HomeRowMetrics.edgePadding, spacing: HomeRowMetrics.recentSpacing
            )
            SectionHeader("Recently played") {
                SectionActions(pager: wide ? recentPager : nil) {
                    Button("See library", systemImage: "chevron.right") { selectTab(.library) }
                        .labelStyle(.trailingIcon)
                        .hydraButton(.text)
                }
            }
            .padding(.top, 8)
            row(pager: recentPager, spacing: HomeRowMetrics.recentSpacing) {
                ForEach(uiState.recentlyPlayed, id: \.game.id) { entry in
                    RecentGameCard(entry: entry, width: cardWidth) { navigate(.game(gameId: entry.game.id)) }
                }
            }
        }
    }

    @ViewBuilder
    private func friendsPlaying(width: CGFloat) -> some View {
        if !uiState.friendsPlaying.isEmpty {
            let wide = width >= AdaptiveLayout.wideLayoutMinWidth
            let cardWidth = AdaptiveLayout.rowItemWidth(
                rowWidth: width, compactWidth: HomeRowMetrics.friendCardWidth, minWidth: HomeRowMetrics.minFriendCardWidth,
                edgePadding: HomeRowMetrics.edgePadding, spacing: HomeRowMetrics.friendSpacing
            )
            SectionHeader("Friends playing now") {
                SectionActions(pager: wide ? friendsPager : nil) {
                    Button("See all") { selectTab(.friends) }.hydraButton(.text)
                }
            }
            .padding(.top, 16)
            row(pager: friendsPager, spacing: HomeRowMetrics.friendSpacing) {
                ForEach(uiState.friendsPlaying, id: \.user.id) { friend in
                    FriendPlayingCard(friend: friend, width: cardWidth) { navigate(profileRoute(friend.user)) }
                }
            }
        }
    }

    private func row(pager: RowPagerState, spacing: CGFloat, @ViewBuilder items: () -> some View) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: spacing) { items() }
                .scrollTargetLayout()
        }
        .contentMargins(.horizontal, HomeRowMetrics.edgePadding, for: .scrollContent)
        .scrollIndicators(.hidden)
        .rowPager(pager)
    }

    @ViewBuilder
    private var catalogue: some View {
        SectionHeader("Catalogue")
            .padding(.top, 16)
        HydraSegmented(selection: Binding(get: { uiState.category }, set: { onCategorySelect($0) }), label: \.label)
            .padding(.horizontal, HomeRowMetrics.edgePadding)
            .padding(.bottom, 4)

        switch uiState.catalogue {
        case .loading:
            ForEach(0..<cataloguePageSize, id: \.self) { _ in
                CatalogueRowPlaceholder().catalogueRowPadding()
            }
        case .error:
            EmptyState(icon: .info, title: "Couldn't load the catalogue", message: "Check your connection and try again.") {
                Button(action: onRetry) {
                    Label("Retry", hydraIcon: .sync)
                }
                .hydraButton(.outline, size: .regular)
            }
            .frame(maxWidth: .infinity)
        case let .success(entries) where entries.isEmpty:
            EmptyState(icon: .search, title: "Nothing here yet", message: "Check back soon for more games.")
                .frame(maxWidth: .infinity)
        case let .success(entries):
            ForEach(entries, id: \.game.id) { entry in
                CatalogueRow(
                    entry: entry,
                    loadStats: loadCardStats,
                    onClick: { navigate(.game(gameId: entry.game.id)) },
                    onAdd: { onAddToLibrary(entry.game) }
                )
                .catalogueRowPadding()
            }
            Text("End of Home")
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.placeholder)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
        }
    }
}

private extension View {
    func catalogueRowPadding() -> some View {
        padding(.horizontal, HomeRowMetrics.edgePadding).padding(.top, 12)
    }
}

private extension ToolbarContent {
    /// The toolbar's `sharedAvatar` / `sharedSearchHeader`: the screen this item opens zooms out
    /// of it. Without the shell's namespace (previews) it does nothing.
    @ToolbarContentBuilder
    func zoomSource(_ id: String, in namespace: Namespace.ID?) -> some ToolbarContent {
        if let namespace {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }
}

/// The profile `user` opens, with what's known of them for its header while it loads.
func profileRoute(_ user: UserSummary) -> AppRoute {
    .profile(
        userId: user.id,
        displayName: user.displayName,
        avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
        isCloudSubscriber: user.isCloudSubscriber
    )
}

// MARK: - Previews

private enum HomePreview {
    static let recentlyPlayed = HomeViewModel.recentlyPlayed(FakeData.libraryGames)
    static let friendsPlaying = [
        Friend(user: FakeData.ana, presence: .inGame, currentGame: CurrentGame(game: FakeData.summary(FakeData.hades), sessionMinutes: 42)),
        Friend(user: FakeData.bruno, presence: .inGame, currentGame: CurrentGame(game: FakeData.summary(FakeData.eldenRing), sessionMinutes: 135)),
    ]
    static let entries = FakeData.games.enumerated().map { index, game in CatalogueEntry(game: game, inLibrary: index == 1) }

    static let loaded = HomeUiState(
        me: FakeData.me, featuredLoading: false, featured: FakeData.witcher, recentlyPlayed: recentlyPlayed,
        friendsPlaying: friendsPlaying, category: .hotNow, catalogue: .success(entries)
    )

    @MainActor static func content(_ state: HomeUiState, badge: Int = 3, signedIn: Bool = true) -> some View {
        NavigationStack {
            HomeContent(uiState: state, notificationsBadge: badge, loadCardStats: { _ in
                GameStats(activePlayers: 12_345, rating: 4.6, reviewCount: 2)
            })
        }
        .environment(\.account, AccountAccess(signedIn: signedIn) {})
        .tint(HydraColors.muted)
        .preferredColorScheme(.dark)
    }
}

#Preview("Loaded") {
    HomePreview.content(HomePreview.loaded)
}

#Preview("Loading") {
    HomePreview.content(HomeUiState(me: FakeData.me), badge: 0)
}

#Preview("Catalogue error, no hero") {
    var state = HomePreview.loaded
    state.featured = nil
    state.catalogue = .error
    return HomePreview.content(state)
}

#Preview("Catalogue empty") {
    var state = HomePreview.loaded
    state.category = .gamesToBeat
    state.catalogue = .success([])
    return HomePreview.content(state)
}

#Preview("Signed out") {
    var state = HomePreview.loaded
    state.me = UserSummary(id: ProfileRepositoryConstants.selfId, displayName: "Guest", avatarUrl: nil, isCloudSubscriber: false)
    state.recentlyPlayed = []
    state.friendsPlaying = []
    return HomePreview.content(state, badge: 0, signedIn: false)
}

#Preview("On fakes") {
    NavigationStack { HomeScreen(dependencies: .fake()) }
        .environment(\.account, AccountAccess(signedIn: true) {})
        .tint(HydraColors.muted)
        .preferredColorScheme(.dark)
}
