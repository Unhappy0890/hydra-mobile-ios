import SwiftUI
import UIKit
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Debug: `-HydraOpen profile.<state>` opens a state behind a tap, for screenshots.
//   Tabs and sheets: profile.library, profile.reviews, profile.gallery, profile.edit, profile.sort, profile.badges,
//   profile.report, profile.block, profile.undo, profile.avatar, profile.viewer, profile.visibility,
//   profile.delete, profile.reportSouvenir, profile.gameActions, profile.crop.
//   Whose profile, and how it loads (ProfileDebug.swift): profile.stranger, profile.private,
//   profile.requestSent, profile.requestReceived, profile.empty, profile.notFound, profile.error,
//   profile.loading.

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct ProfileScreen: View {
    private let userId: String
    @State private var model: ProfileViewModel

    public init(userId: String, displayName: String?, avatarURL: URL?, isCloudSubscriber: Bool, souvenirId: String?, dependencies: HydraDependencies) {
        #if DEBUG
        let scenario = ProfileDebug.scenario(userId: userId, dependencies: dependencies)
        let userId = scenario.userId
        let dependencies = scenario.dependencies
        #endif
        self.userId = userId
        _model = State(initialValue: ProfileViewModel(
            userId: userId, displayName: displayName, avatarURL: avatarURL, isCloudSubscriber: isCloudSubscriber,
            souvenirId: souvenirId, dependencies: dependencies
        ))
    }

    public var body: some View {
        ProfileContent(model: model)
            .task { await model.start() }
            .sharedAvatarDestination(userId)
    }
}

/// The page's measurements, Android's constants.
enum ProfileLayout {
    /// How much of the banner shows below the top bar at rest (Android's 176 dp hero, less its bar).
    static let bannerBelowBar: CGFloat = 80
    static let avatarOverlap: CGFloat = 44
    /// Scroll at which the banner is under the top bar and has faded out.
    static let bannerFadeDistance: CGFloat = 80
    /// Where the name starts: below the hero and the identity's top padding.
    static let nameTop: CGFloat = bannerBelowBar + avatarOverlap + 16
    static let titleRise: CGFloat = 8
    static let cardSpacing: CGFloat = 10
    static let tabsTopPadding: CGFloat = 24
    static let tabSwipeDistance: CGFloat = 72
}

enum ProfileTab: Int, CaseIterable {
    case library, reviews, gallery
}

enum ProfileDialog: Identifiable {
    case undoFriendship, block

    var id: Self { self }
}

/// The profile's states: loading, not found, failed, signed out on your own, or the page.
struct ProfileContent: View {
    let model: ProfileViewModel
    @State private var tab: ProfileTab
    @State private var bar = HeroBarState()
    @State private var reporting = false
    @State private var dialog: ProfileDialog?
    @State private var editing = false
    @State private var reviewActions: ReviewActions
    @Environment(\.account) private var account
    @Environment(\.toast) private var toast
    @Environment(\.signInSnackbar) private var signInSnackbar
    @Environment(\.selectTab) private var selectTab

    init(model: ProfileViewModel) {
        self.model = model
        _tab = State(initialValue: model.initialSouvenirId != nil ? .gallery : .library)
        _reviewActions = State(initialValue: ReviewActions(
            onVote: model.voteReview,
            onDelete: model.deleteReview,
            onReport: model.reportReview,
            canDelete: { [weak model] review in
                MainActor.assumeIsolated { model?.uiState.profile?.relation == .myself || review.isOwn }
            }
        ))
    }

    var body: some View {
        let profile = model.uiState.profile
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background)
            .navigationTitle(profile?.user.displayName ?? model.preview?.displayName ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar { toolbar(profile) }
            .reviewActionsHost(reviewActions)
            .confirmationDialog(
                dialogTitle(profile),
                isPresented: Binding(get: { dialog != nil }, set: { if !$0 { dialog = nil } }),
                titleVisibility: .visible,
                presenting: dialog
            ) { shown in
                Button(shown == .block ? "Block user" : "Undo friendship", role: .destructive) {
                    if shown == .block { model.blockUser() } else { model.undoFriendship() }
                }
                Button("Cancel", role: .cancel) {}
            } message: { shown in
                let name = profile?.user.displayName ?? ""
                Text(shown == .block ? "This will block \(name)" : "This will undo your friendship with \(name)")
            }
            .hydraSheet(isPresented: $reporting) {
                ReportSheet(target: .profile) { reason, description in
                    reporting = false
                    model.reportUser(reason, description)
                }
            }
            .sheet(isPresented: Binding(get: { editing && profile?.relation == .myself }, set: { editing = $0 })) {
                if let profile {
                    EditProfileSheet(model: model, profile: profile) {
                        editing = false
                        selectTab(.settings)
                    }
                }
            }
            .onChange(of: model.events, initial: true) {
                for event in model.takeEvents() {
                    toast(Toast(event.message, style: event.isFailure ? .failure : .success))
                }
            }
            #if DEBUG
            .task(id: profile?.user.id) { openDebugState(profile) }
            #endif
    }

    @ViewBuilder private var content: some View {
        switch model.uiState {
        case .loading:
            if let preview = model.preview {
                ProfileLoadingView(user: preview)
            } else {
                ProgressView().tint(HydraColors.muted)
            }
        case .notFound:
            EmptyState(icon: .user, title: "User not found", message: "This profile doesn't exist or is no longer available.")
        case .error:
            EmptyState(icon: .globe, title: "Couldn't load this profile", message: "Check your connection and try again.") {
                Button { model.retry() } label: { Label("Retry", hydraIcon: .sync) }
                    .hydraButton(.outline, size: .regular)
            }
        case let .success(profile) where !account.signedIn && profile.relation == .myself:
            // Signed out, your own profile is only a placeholder.
            SignInPrompt(icon: .user, title: "Sign in to see your profile", message: "Your games, playtime, reviews and souvenirs show up here.")
        case let .success(profile):
            ProfileBody(
                model: model,
                profile: profile,
                tab: $tab,
                bar: $bar,
                reviewActions: reviewActions,
                menu: menu(profile),
                onEditProfile: { editing = true }
            )
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ profile: UserProfile?) -> some ToolbarContent {
        // The name fades and rises into the bar as the page's own heading slides under it.
        ToolbarItem(placement: .principal) {
            let shown = bar.title(top: ProfileLayout.nameTop)
            Text(profile?.user.displayName ?? "")
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
                .opacity(shown)
                .offset(y: (1 - shown) * ProfileLayout.titleRise)
                .accessibilityHidden(shown < 0.5)
        }
        if let profile, account.signedIn || profile.relation != .myself {
            if profile.relation == .myself {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: shareText(profile)) { Label("Share profile", hydraIcon: .share) }
                }
            } else if bar.title(top: ProfileLayout.nameTop) > 0.5 {
                // The hero's action row holds the menu; the bar offers it once that row has gone.
                ToolbarItem(placement: .topBarTrailing) {
                    Menu { menu(profile) } label: { Label("More options", hydraIcon: .moreVertical) }
                }
            }
        }
    }

    private func menu(_ profile: UserProfile) -> ProfileMenu {
        ProfileMenu(
            profile: profile,
            shareText: shareText(profile),
            onCopyFriendCode: { copyFriendCode(profile.user.id) },
            onReport: {
                if account.signedIn { reporting = true } else { signInSnackbar("Sign in to report this profile") }
            },
            onUndoFriendship: { dialog = .undoFriendship },
            onBlock: { dialog = .block }
        )
    }

    private func dialogTitle(_ profile: UserProfile?) -> String {
        dialog == .block ? "Block \(profile?.user.displayName ?? "")?" : "Undo friendship?"
    }

    /// Copies a friend code (a user's id, as on desktop) and says so.
    private func copyFriendCode(_ code: String) {
        UIPasteboard.general.string = code
        toast(Toast("Friend code copied", style: .success))
    }

    #if DEBUG
    private func openDebugState(_ profile: UserProfile?) {
        guard let profile, let state = ProfileDebug.openState else { return }
        switch state {
        case "reviews": tab = .reviews
        case "gallery", "viewer", "visibility", "delete", "reportSouvenir": tab = .gallery
        case "edit", "crop": editing = profile.relation == .myself
        case "report": reporting = true
        case "block": dialog = .block
        case "undo": dialog = .undoFriendship
        default: break
        }
    }
    #endif
}

/// Shares your friend code, or someone else's name and code.
func shareText(_ profile: UserProfile) -> String {
    profile.relation == .myself
        ? "Add me on Hydra! My friend code is \(profile.user.id)"
        : "\(profile.user.displayName) on Hydra. Friend code: \(profile.user.id)"
}

/// The loaded page: hero, identity, stats, strips, then the tabs, which stick under the bar.
struct ProfileBody: View {
    let model: ProfileViewModel
    let profile: UserProfile
    @Binding var tab: ProfileTab
    @Binding var bar: HeroBarState
    let reviewActions: ReviewActions
    let menu: ProfileMenu
    let onEditProfile: @MainActor () -> Void

    @State private var savedFilter: GalleryFilter
    @State private var groupByGame = false
    @State private var viewingKey: GalleryItem.ID?
    @State private var linkedSouvenirOpened = false
    @State private var linkedPageRequested: Int?
    @State private var reportingSouvenirId: String?
    @State private var visibilitySouvenirId: String?
    @State private var deletingSouvenirId: String?
    @State private var viewingAvatar: FullscreenImage.ID?
    @State private var showBadges = false
    @State private var showSort = false
    @State private var actionsGameId: String?
    @State private var width: CGFloat = 0
    @State private var viewport: CGFloat = 0
    @State private var topInset: CGFloat = 0
    @State private var tabsAnchor: CGFloat = 0
    @State private var tabsHeight: CGFloat = 0
    @State private var fillerTop: CGFloat = 0
    @Environment(\.account) private var account
    @Environment(\.navigate) private var navigate
    @Environment(\.selectTab) private var selectTab
    @Environment(\.signInSnackbar) private var signInSnackbar
    @Environment(\.hydraAPIURL) private var apiURL

    private static let tabsAnchorID = "profile-tabs"

    init(
        model: ProfileViewModel,
        profile: UserProfile,
        tab: Binding<ProfileTab>,
        bar: Binding<HeroBarState>,
        reviewActions: ReviewActions,
        menu: ProfileMenu,
        onEditProfile: @escaping @MainActor () -> Void
    ) {
        self.model = model
        self.profile = profile
        _tab = tab
        _bar = bar
        self.reviewActions = reviewActions
        self.menu = menu
        self.onEditProfile = onEditProfile
        _savedFilter = State(initialValue: model.initialSouvenirId != nil ? .souvenirs : .all)
    }

    private var isSelf: Bool { profile.relation == .myself }
    private var galleryFilter: GalleryFilter { model.screenshotFeatures.enabled ? savedFilter : .souvenirs }
    private var gallery: [GalleryItem] {
        galleryItems(filter: galleryFilter, souvenirs: model.souvenirs, screenshots: model.screenshots, groupByGame: groupByGame)
    }

    /// Three covers a row on a phone, like the Library's compact grid; as many as fit on wider windows.
    private var columns: Int {
        guard width >= AdaptiveLayout.wideLayoutMinWidth else { return 3 }
        return max(AdaptiveLayout.columnCount(available: width - 32, minWidth: AdaptiveLayout.minCoverWidth, spacing: ProfileLayout.cardSpacing), 3)
    }

    /// Whether the list's tab row has slid under the bar (the pinned copy shows instead).
    private var tabsStuck: Bool { tabsAnchor + ProfileLayout.tabsTopPadding < topInset + 0.5 }

    var body: some View {
        let gallery = gallery
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ProfileHero(profile: profile, scrolled: bar.scrolled, menu: menu, actions: heroActions) {
                        if profile.user.avatarUrl != nil { viewingAvatar = profile.user.avatarImageUrl(apiURL: apiURL) }
                    }
                    ProfileIdentity(profile: profile) { showBadges = true }
                    if profile.isPrivate {
                        LockedProfile()
                    } else {
                        ProfileStatsCard(stats: profile.stats, showCloudHint: isSelf && !profile.user.isCloudSubscriber)
                            .padding(.horizontal, 16)
                            .padding(.top, 24)
                        if !profile.recentGames.isEmpty {
                            RecentGamesStrip(games: profile.recentGames) { navigate(.game(gameId: $0)) }
                        }
                        if profile.showsFriendsStrip {
                            FriendsStrip(
                                profile: profile,
                                onFriendClick: { user in
                                    navigate(.profile(userId: user.id, displayName: user.displayName, avatarURL: user.avatarUrl.flatMap(URL.init(string:)), isCloudSubscriber: user.isCloudSubscriber))
                                },
                                onViewAll: {
                                    if isSelf {
                                        selectTab(.friends)
                                    } else {
                                        navigate(.profileFriends(userId: profile.user.id, displayName: profile.user.displayName, total: profile.stats.friends))
                                    }
                                },
                                onAdd: { selectTab(.friends) }
                            )
                        }
                        Color.clear
                            .frame(height: ProfileLayout.tabsTopPadding)
                            .id(Self.tabsAnchorID)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .scrollView(axis: .vertical)).minY } action: { tabsAnchor = $0 }
                        Section {
                            tabContent(gallery: gallery)
                            Color.clear
                                .frame(height: fillerHeight)
                                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .scrollView(axis: .vertical)).minY } action: { fillerTop = $0 }
                        } header: {
                            ProfileTabs(
                                selected: tab,
                                reviewCount: profile.reviews.count,
                                galleryCount: galleryCount,
                                onSelect: { select($0, proxy: proxy) }
                            )
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabsHeight = $0 }
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .trackHeroBar($bar)
            .onScrollGeometryChange(for: CGFloat.self) { $0.containerSize.height } action: { _, height in viewport = height }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .refreshable { await model.refresh() }
            #if DEBUG
            .task { await scrollToTabsForDebug(proxy) }
            #endif
        }
        .fullscreenImageViewer(
            images: [FullscreenImage(url: profile.user.avatarImageUrl(apiURL: apiURL), accessibilityLabel: "Profile picture of \(profile.user.displayName)")],
            selection: $viewingAvatar
        )
        .hydraSheet(isPresented: $showSort) {
            ProfileSortSheet(
                tab: tab,
                galleryFilter: galleryFilter,
                isCloudSubscriber: profile.user.isCloudSubscriber,
                model: model,
                groupByGame: $groupByGame
            )
        }
        .sheet(isPresented: Binding(get: { showBadges && !profile.badges.isEmpty }, set: { showBadges = $0 })) {
            BadgesSheet(badges: profile.badges)
        }
        .sheet(item: Binding(get: { actionsGame.map(GameActionsItem.init) }, set: { actionsGameId = $0?.game.game.id })) { item in
            GameActionsSheet(
                game: item.game,
                isFavorite: model.favoriteIds.contains(item.game.game.id),
                onTogglePinned: {
                    actionsGameId = nil
                    model.togglePinned(item.game)
                },
                onToggleFavorite: {
                    actionsGameId = nil
                    model.toggleFavorite(item.game)
                },
                onOpen: {
                    actionsGameId = nil
                    navigate(.game(gameId: item.game.game.id))
                }
            )
            .presentationDragIndicator(.visible)
        }
        .galleryViewer(items: gallery, selection: viewerSelection(gallery), actions: viewerActions, onLoadMore: loadMoreGallery) { viewer in
            viewer
                .sheet(item: visibilityBinding) { souvenir in
                    SouvenirVisibilitySheet(current: souvenir.souvenir.visibility) { visibility in
                        visibilitySouvenirId = nil
                        model.setSouvenirVisibility(souvenir.souvenir, visibility)
                    } onCancel: {
                        visibilitySouvenirId = nil
                    }
                    .presentationDetents([.height(300)])
                    .presentationDragIndicator(.visible)
                }
                .confirmationDialog(
                    "Delete this souvenir?",
                    isPresented: Binding(get: { deletingSouvenir != nil }, set: { if !$0 { deletingSouvenirId = nil } }),
                    titleVisibility: .visible,
                    presenting: deletingSouvenir
                ) { souvenir in
                    Button("Delete", role: .destructive) {
                        deletingSouvenirId = nil
                        if viewingKey == GalleryItem.souvenir(souvenir).key { viewingKey = nil }
                        model.deleteSouvenir(souvenir)
                    }
                    Button("Cancel", role: .cancel) {}
                } message: { _ in
                    Text("The screenshot is removed from your profile. This can't be undone.")
                }
                .hydraSheet(item: reportingBinding) { souvenir in
                    ReportSheet(target: .souvenir) { reason, description in
                        reportingSouvenirId = nil
                        model.reportSouvenir(souvenir.souvenir, reason, description)
                    }
                }
        }
        .onChange(of: linkedSouvenirKey, initial: true) { openLinkedSouvenir() }
        .onChange(of: visibilitySouvenirId) { if visibilitySouvenirId != nil && visibilitySouvenir == nil { visibilitySouvenirId = nil } }
        .onChange(of: deletingSouvenirId) { if deletingSouvenirId != nil && deletingSouvenir == nil { deletingSouvenirId = nil } }
        #if DEBUG
        .task { openDebugState() }
        #endif
    }

    // MARK: Tabs

    @ViewBuilder
    private func tabContent(gallery: [GalleryItem]) -> some View {
        Group {
            switch tab {
            case .library:
                ProfileLibraryTab(
                    profile: profile,
                    state: model.library,
                    columns: columns,
                    isSelf: isSelf,
                    onSortClick: { showSort = true },
                    onGameClick: openLibraryGame,
                    onGameLongClick: { actionsGameId = $0.game.id },
                    onRetry: { model.loadMoreLibrary() }
                )
            case .reviews:
                ProfileReviewsTab(profile: profile, reviewActions: reviewActions)
            case .gallery:
                ProfileGalleryTab(
                    filter: galleryFilter,
                    showFilters: model.screenshotFeatures.enabled,
                    souvenirs: model.souvenirs,
                    souvenirNotice: model.souvenirNotice,
                    screenshots: model.screenshots,
                    items: gallery,
                    isSelf: isSelf,
                    isRemote: profile.relation == .unknown,
                    groupByGame: groupByGame,
                    onFilter: selectFilter,
                    onSortClick: { showSort = true },
                    onItemClick: { viewingKey = $0.key },
                    onRetryScreenshots: { model.retryScreenshots() },
                    onDismissNotice: { model.dismissSouvenirNotice() }
                )
            }
        }
        .modifier(TabSwipe(enabled: !profile.isPrivate) { step in
            if let next = ProfileTab(rawValue: tab.rawValue + step) { tab = next }
        })
        // Library and the gallery load a page at a time as the list nears its end.
        Color.clear
            .frame(height: 1)
            .task(id: LoadMoreKey(tab: tab, librarySkip: model.library.nextSkip, souvenirSkip: model.souvenirs.nextSkip, screenshotCursor: model.screenshots.nextCursor)) {
                switch tab {
                case .library: model.loadMoreLibrary()
                case .gallery: loadMoreGallery()
                case .reviews: break
                }
            }
    }

    /// Switching while stuck starts the new tab at its top rather than somewhere in the old one's scroll.
    private func select(_ selected: ProfileTab, proxy: ScrollViewProxy) {
        let landOnTabs = tabsStuck && selected != tab
        tab = selected
        if landOnTabs {
            Task { @MainActor in
                await Task.yield()
                proxy.scrollTo(Self.tabsAnchorID, anchor: UnitPoint(x: 0, y: 0))
            }
        }
    }

    /// Room under a short tab so its row can still reach the bar.
    /// `viewport` is the height between the bars, so the row reaching the top needs the tab's
    /// content, the filler and the bottom padding to fill the rest of it.
    private var fillerHeight: CGFloat {
        let tabsBottom = tabsAnchor + ProfileLayout.tabsTopPadding + tabsHeight
        guard fillerTop > tabsBottom else { return 0 }
        return max(viewport - tabsHeight - (fillerTop - tabsBottom) - 24, 0)
    }

    private var galleryCount: Int {
        model.souvenirs.total + (model.screenshotFeatures.enabled ? model.screenshots.total ?? 0 : 0)
    }

    private var heroActions: ProfileHeroActions {
        ProfileHeroActions(
            onEditProfile: onEditProfile,
            onMessage: { user in
                navigate(.conversation(friendId: user.id, displayName: user.displayName, avatarURL: user.avatarUrl.flatMap(URL.init(string:)), isCloudSubscriber: user.isCloudSubscriber))
            },
            onSendRequest: { model.sendRequest() },
            onCancelRequest: { model.cancelRequest() },
            onAcceptRequest: { model.acceptRequest() },
            onRefuseRequest: { model.refuseRequest() }
        )
    }

    private func openLibraryGame(_ game: LibraryGame) {
        let canCompare = !isSelf && model.cloudActive && profile.user.isCloudSubscriber && game.achievementsTotal > 0
        if canCompare {
            navigate(.compareAchievements(gameId: game.game.id, userId: profile.user.id))
        } else {
            navigate(.game(gameId: game.game.id))
        }
    }

    // MARK: Gallery

    private func selectFilter(_ filter: GalleryFilter) {
        if filter == .all {
            model.setSouvenirSort(.recent)
            model.setScreenshotGame(nil)
            model.setScreenshotSort(.recent)
        }
        savedFilter = filter
    }

    private func loadMoreGallery() {
        if galleryFilter != .screenshots { model.loadMoreSouvenirs() }
        if galleryFilter != .souvenirs { model.loadMoreScreenshots() }
    }

    private var linkedSouvenirKey: LinkedSouvenirKey {
        LinkedSouvenirKey(ids: model.souvenirs.souvenirs.map(\.id), loading: model.souvenirs.loading, nextSkip: model.souvenirs.nextSkip)
    }

    /// Opens the souvenir the route links to once it's loaded, paging until it shows up.
    private func openLinkedSouvenir() {
        let souvenirs = model.souvenirs
        guard !linkedSouvenirOpened, let id = model.initialSouvenirId, !souvenirs.loading else { return }
        if let souvenir = souvenirs.souvenirs.first(where: { $0.id == id }) {
            linkedSouvenirOpened = true
            viewingKey = GalleryItem.souvenir(souvenir).key
        } else if let next = souvenirs.nextSkip, next != linkedPageRequested {
            linkedPageRequested = next
            model.loadMoreSouvenirs()
        } else if !souvenirs.souvenirs.isEmpty {
            linkedSouvenirOpened = true
        }
    }

    private func viewerSelection(_ gallery: [GalleryItem]) -> Binding<GalleryItem.ID?> {
        Binding(
            get: { viewingKey.flatMap { key in gallery.contains { $0.key == key } ? key : nil } },
            set: { viewingKey = $0 }
        )
    }

    private var viewerActions: GalleryViewerActions {
        let signedIn = account.signedIn
        let like: @MainActor (Souvenir) -> Void = { souvenir in
            if signedIn { model.toggleSouvenirLike(souvenir) } else { signInSnackbar("Sign in to like this souvenir") }
        }
        let likeScreenshot: @MainActor (Screenshot) -> Void = { shot in
            if signedIn { model.toggleScreenshotLike(shot) } else { signInSnackbar("Sign in to like this souvenir") }
        }
        let openScreenshot: @MainActor (Screenshot) -> Void = { shot in
            viewingKey = nil
            openScreenshotPage(shot)
        }
        var actions = GalleryViewerActions(onSouvenirLike: like, onScreenshotLike: likeScreenshot, onScreenshotDetails: openScreenshot)
        if model.screenshotFeatures.comments { actions.onScreenshotComments = openScreenshot }
        if !isSelf && signedIn {
            actions.onReportClick = { @MainActor souvenir in reportingSouvenirId = souvenir.id }
        }
        if isSelf {
            actions.onVisibilityClick = { @MainActor souvenir in visibilitySouvenirId = souvenir.id }
            actions.onDeleteClick = { @MainActor souvenir in deletingSouvenirId = souvenir.id }
        }
        actions.onGameClick = { @MainActor gameId in
            viewingKey = nil
            navigate(.game(gameId: gameId))
        }
        return actions
    }

    private func openScreenshotPage(_ screenshot: Screenshot) {
        let keys = model.screenshots.screenshots.map { ScreenshotBrowse.key($0.ref) }
        navigate(.screenshot(ownerId: screenshot.owner.id, screenshotId: screenshot.id, browse: ScreenshotBrowse.around(keys, ScreenshotBrowse.key(screenshot.ref))))
    }

    private func souvenir(_ id: String?) -> Souvenir? {
        id.flatMap { id in model.souvenirs.souvenirs.first { $0.id == id } }
    }

    private var visibilitySouvenir: Souvenir? { souvenir(visibilitySouvenirId) }
    private var deletingSouvenir: Souvenir? { souvenir(deletingSouvenirId) }

    private var visibilityBinding: Binding<SouvenirItem?> {
        Binding(get: { visibilitySouvenir.map(SouvenirItem.init) }, set: { visibilitySouvenirId = $0?.id })
    }

    private var reportingBinding: Binding<SouvenirItem?> {
        Binding(get: { souvenir(reportingSouvenirId).map(SouvenirItem.init) }, set: { reportingSouvenirId = $0?.id })
    }

    private var actionsGame: LibraryGame? {
        actionsGameId.flatMap { id in (model.library.pinned + model.library.games).first { $0.game.id == id } }
    }

    #if DEBUG
    /// `profile.library`, `profile.reviews` and `profile.gallery` scroll the tabs up under the bar.
    private func scrollToTabsForDebug(_ proxy: ScrollViewProxy) async {
        guard let state = ProfileDebug.openState, ["library", "reviews", "gallery"].contains(state) else { return }
        try? await Task.sleep(for: .milliseconds(700))
        proxy.scrollTo(Self.tabsAnchorID, anchor: UnitPoint(x: 0, y: 0))
    }

    private func openDebugState() {
        guard let state = ProfileDebug.openState else { return }
        let first = gallery.first
        switch state {
        case "sort": showSort = true
        case "badges": showBadges = true
        case "avatar": viewingAvatar = profile.user.avatarImageUrl(apiURL: apiURL)
        case "viewer": viewingKey = first?.key
        case "visibility", "delete", "reportSouvenir":
            guard let souvenir = model.souvenirs.souvenirs.first else { return }
            viewingKey = GalleryItem.souvenir(souvenir).key
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                switch state {
                case "visibility": visibilitySouvenirId = souvenir.id
                case "delete": deletingSouvenirId = souvenir.id
                default: reportingSouvenirId = souvenir.id
                }
            }
        case "gameActions":
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                actionsGameId = model.library.games.first?.game.id
            }
        default: break
        }
    }
    #endif
}

/// What the tab's next page depends on: a change while the list's end shows asks again.
private struct LoadMoreKey: Hashable {
    let tab: ProfileTab
    let librarySkip: Int?
    let souvenirSkip: Int?
    let screenshotCursor: String?
}

private struct LinkedSouvenirKey: Equatable {
    let ids: [String]
    let loading: Bool
    let nextSkip: Int?
}

/// A souvenir as a sheet item.
struct SouvenirItem: Identifiable {
    let souvenir: Souvenir
    var id: String { souvenir.id }
}

private struct GameActionsItem: Identifiable {
    let game: LibraryGame
    var id: String { game.game.id }
}

/// Swiping sideways across a tab's content moves to the next or previous tab, as on Android.
private struct TabSwipe: ViewModifier {
    let enabled: Bool
    let onStep: @MainActor (Int) -> Void
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let dx = value.translation.width
                    guard enabled, abs(dx) >= ProfileLayout.tabSwipeDistance, abs(dx) > abs(value.translation.height) * 2 else { return }
                    let towardsNext = layoutDirection == .rightToLeft ? dx > 0 : dx < 0
                    onStep(towardsNext ? 1 : -1)
                },
            isEnabled: enabled
        )
    }
}

/// The keys `AppRoute.screenshot(browse:)` carries, windowed around the open one.
// TODO(shared): ScreenshotsFeature's `BrowseKeys` does this; a HydraUI home would let features share it.
enum ScreenshotBrowse {
    static let window = 50

    static func key(_ ref: ScreenshotRef) -> String { "\(ref.ownerId)/\(ref.screenshotId)" }

    static func around(_ keys: [String], _ key: String) -> [String] {
        guard let index = keys.firstIndex(of: key) else { return [] }
        return Array(keys[max(index - window, 0)..<min(index + window + 1, keys.count)])
    }
}

extension UserProfile {
    /// Friends show under the stats when there are some to show, and always on your own profile.
    var showsFriendsStrip: Bool { !friends.isEmpty || relation == .myself }
}

#Preview("Friend") {
    NavigationStack {
        ProfileScreen(userId: FakeData.ana.id, displayName: FakeData.ana.displayName, avatarURL: nil, isCloudSubscriber: false, souvenirId: nil, dependencies: .fake())
    }
    .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
    .preferredColorScheme(.dark)
}

#Preview("Your profile") {
    NavigationStack {
        ProfileScreen(userId: FakeData.me.id, displayName: nil, avatarURL: nil, isCloudSubscriber: true, souvenirId: nil, dependencies: .fake())
    }
    .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
    .preferredColorScheme(.dark)
}

#Preview("Stranger") {
    NavigationStack {
        ProfileScreen(userId: FakeData.stranger.id, displayName: FakeData.stranger.displayName, avatarURL: nil, isCloudSubscriber: false, souvenirId: nil, dependencies: .fake())
    }
    .environment(\.account, AccountAccess(signedIn: true, requestSignIn: {}))
    .preferredColorScheme(.dark)
}

#Preview("Not found") {
    NavigationStack {
        ProfileScreen(userId: "u-nobody", displayName: nil, avatarURL: nil, isCloudSubscriber: false, souvenirId: nil, dependencies: .fake())
    }
    .preferredColorScheme(.dark)
}

#Preview("Signed out, your own") {
    NavigationStack {
        ProfileScreen(userId: FakeData.me.id, displayName: nil, avatarURL: nil, isCloudSubscriber: false, souvenirId: nil, dependencies: .fake(signedIn: false))
    }
    .preferredColorScheme(.dark)
}
