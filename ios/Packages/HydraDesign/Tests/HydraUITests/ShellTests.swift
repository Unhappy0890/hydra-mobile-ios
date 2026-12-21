import Foundation
import SwiftUI
import Testing
import HydraData
import HydraModel
@testable import HydraUI

/// Polls `condition` on the main actor until it holds or two seconds pass.
@MainActor private func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<200 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// `HydraDependencies.fake()` with some repositories swapped.
private func dependencies(
    onboarded: Bool = true,
    signedIn: Bool = true,
    friends: (any FriendsRepository)? = nil,
    cloud: (any CloudRepository)? = nil,
    profile: (any ProfileRepository)? = nil,
    displayPreferences: (any DisplayPreferencesRepository)? = nil,
    chat: (any ChatRepository)? = nil,
    officialChat: (any OfficialChatRepository)? = nil,
    leaderboards: (any LeaderboardsRepository)? = nil,
    notifications: (any NotificationsRepository)? = nil,
    networkMonitor: (any NetworkMonitor)? = nil,
    library: (any LibraryRepository)? = nil
) -> HydraDependencies {
    let base = HydraDependencies.fake(signedIn: signedIn, onboarded: onboarded)
    return HydraDependencies(
        environment: base.environment,
        api: base.api,
        catalogue: base.catalogue,
        library: library ?? base.library,
        librarySearchHistory: base.librarySearchHistory,
        friends: friends ?? base.friends,
        chat: chat ?? base.chat,
        officialChat: officialChat ?? base.officialChat,
        profile: profile ?? base.profile,
        recompilations: base.recompilations,
        cloud: cloud ?? base.cloud,
        leaderboards: leaderboards ?? base.leaderboards,
        screenshots: base.screenshots,
        notifications: notifications ?? base.notifications,
        displayPreferences: displayPreferences ?? base.displayPreferences,
        searchHistory: base.searchHistory,
        settings: base.settings,
        session: base.session,
        onboarding: base.onboarding,
        networkMonitor: networkMonitor ?? base.networkMonitor,
        push: base.push
    )
}

/// Counts `refreshCount()` calls; everything else is the fake's.
private final class CountingNotifications: NotificationsRepository, @unchecked Sendable {
    let base = FakeNotificationsRepository()
    private(set) var refreshes = 0

    var unreadCount: AsyncStream<Int> { base.unreadCount }
    var currentUnreadCount: Int { base.currentUnreadCount }
    func changes() -> AsyncStream<Void> { base.changes() }
    func refreshCount() async throws { refreshes += 1 }
    func page(skip: Int, take: Int, unreadOnly: Bool) async throws -> NotificationPage { try await base.page(skip: skip, take: take, unreadOnly: unreadOnly) }
    func markRead(id: String) async throws -> Bool { try await base.markRead(id: id) }
    func markAllRead() async throws -> Bool { try await base.markAllRead() }
    func delete(id: String, wasUnread: Bool) async throws -> Bool { try await base.delete(id: id, wasUnread: wasUnread) }
    func clearAll() async throws -> Bool { try await base.clearAll() }
    func fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?) async throws -> HydraNotification {
        try await base.fromPush(id: id, type: type, variablesJson: variablesJson, pictureUrl: pictureUrl, url: url)
    }
}

/// Records `setForeground`; everything else is the fake's.
private final class ForegroundOfficialChat: OfficialChatRepository, @unchecked Sendable {
    let base: FakeOfficialChatRepository
    private(set) var foregrounds: [Bool] = []

    init(unread: Int = 1) { base = FakeOfficialChatRepository(unread: unread) }

    var thread: AsyncStream<ChatThread> { base.thread }
    var currentThread: ChatThread { base.currentThread }
    var unreadCount: AsyncStream<Int> { base.unreadCount }
    var currentUnreadCount: Int { base.currentUnreadCount }
    func open() async throws { try await base.open() }
    func loadOlder() async throws { try await base.loadOlder() }
    func markRead() { base.markRead() }
    func setForeground(foreground: Bool) { foregrounds.append(foreground) }
}

@MainActor @Suite struct AppShellModelTests {
    @Test func onboardedGoesToTheTabsAndReportsTheStart() async {
        var launches: [AppShellModel.Launch] = []
        let model = AppShellModel(dependencies: dependencies()) { launches.append($0) }
        let running = Task { await model.start() }
        defer { running.cancel() }
        #expect(await eventually { model.launch == .main })
        #expect(launches == [.main])
    }

    @Test func notOnboardedShowsOnboarding() async {
        let model = AppShellModel(dependencies: dependencies(onboarded: false))
        let running = Task { await model.start() }
        defer { running.cancel() }
        #expect(await eventually { model.launch == .onboarding })
    }

    private func launch(
        with icon: AppIcon,
        signedIn: Bool = true,
        cloudMember: Bool = true,
        badges: [String] = [],
        keeps expected: AppIcon
    ) async -> Bool {
        let preferences = PreferencesDisplayRepository(store: InMemoryKeyValueStore())
        preferences.setAppIcon(icon)
        var profile = FakeData.profile(for: FakeData.me)
        profile.badges = badges.map { Badge(name: $0, title: $0, description: "", imageUrl: "", unlockedAt: 0) }
        let model = AppShellModel(dependencies: dependencies(
            signedIn: signedIn,
            cloud: FakeCloudRepository(active: cloudMember),
            profile: FakeProfileRepository(me: FakeData.me, profiles: [profile]),
            displayPreferences: preferences
        ))
        let running = Task { await model.start() }
        defer { running.cancel() }
        let reached = await eventually { model.launch != .loading && preferences.currentPreferences.appIcon == expected }
        try? await Task.sleep(for: .milliseconds(100))
        return reached && preferences.currentPreferences.appIcon == expected
    }

    @Test func signingOutFallsBackFromGatedIconsOnly() async {
        #expect(await launch(with: .cloud, signedIn: false, keeps: .default))
        #expect(await launch(with: .neo, signedIn: false, badges: ["TESTER_NEO"], keeps: .default))
        #expect(await launch(with: .christmas, signedIn: false, keeps: .christmas))
    }

    @Test func anEndedMembershipFallsBackFromCloudIcons() async {
        #expect(await launch(with: .cloudTeal, cloudMember: false, keeps: .default))
        #expect(await launch(with: .cloudTeal, cloudMember: true, keeps: .cloudTeal))
        #expect(await launch(with: .graphite, cloudMember: false, keeps: .graphite))
    }

    @Test func aBadgeIconNeedsItsBadge() async {
        #expect(await launch(with: .recap2026, keeps: .default))
        #expect(await launch(with: .recap2026, badges: ["HYDRA_2026_RECAP"], keeps: .recap2026))
        #expect(await launch(with: .neo, cloudMember: false, badges: ["TESTER_NEO"], keeps: .neo))
    }

    /// Android's `signIn()`: a guest's "Sign in" goes back to onboarding, where signing in lives.
    @Test func guestSignInGoesBackToOnboarding() async {
        var launches: [AppShellModel.Launch] = []
        let model = AppShellModel(dependencies: dependencies()) { launches.append($0) }
        let running = Task { await model.start() }
        defer { running.cancel() }
        #expect(await eventually { model.launch == .main })
        model.requestSignIn()
        #expect(await eventually { model.launch == .onboarding })
        #expect(launches == [.main, .onboarding])
    }

    @Test func friendsBadgeCountsReceivedRequestsAndUnreadMessages() async {
        let requests = [
            FriendRequest(id: "r1", user: FakeData.ana, direction: .received, createdAt: 0),
            FriendRequest(id: "r2", user: FakeData.bruno, direction: .received, createdAt: 0),
            FriendRequest(id: "r3", user: FakeData.me, direction: .sent, createdAt: 0),
        ]
        let model = AppShellModel(dependencies: dependencies(
            friends: FakeFriendsRepository(requests: requests),
            chat: FakeChatRepository(unread: [FakeData.ana.id: 3, FakeData.bruno.id: 1]),
            officialChat: FakeOfficialChatRepository(unread: 2)
        ))
        let running = Task { await model.start() }
        defer { running.cancel() }
        #expect(await eventually { model.friendsBadge == 2 + 4 + 2 })
    }

    /// Android's `notificationsBadge = notificationsRepository.unreadCount`, for the bells.
    @Test func notificationsBadgeFollowsTheUnreadCount() async throws {
        let notifications = FakeNotificationsRepository()
        let model = AppShellModel(dependencies: dependencies(notifications: notifications))
        let unread = notifications.currentUnreadCount
        #expect(model.notificationsBadge == unread)
        let running = Task { await model.start() }
        defer { running.cancel() }
        _ = try await notifications.markAllRead()
        #expect(await eventually { model.notificationsBadge == 0 })
    }

    @Test func badgeTextCapsAt99AndHidesAtZero() {
        #expect(AppShellModel.badgeText(0) == nil)
        #expect(AppShellModel.badgeText(7) == "7")
        #expect(AppShellModel.badgeText(99) == "99")
        #expect(AppShellModel.badgeText(100) == "99+")
        #expect(AppShellModel.badgeAccessibilityLabel(12) == "12 new")
    }

    @Test func rankingTabFollowsTheLeaderboardsFlag() async {
        let leaderboards = FakeLeaderboardsRepository(features: LeaderboardFeatures(known: false, enabled: false, extended: false, reports: false))
        let model = AppShellModel(dependencies: dependencies(leaderboards: leaderboards))
        // The first value is the repository's current one, before any stream arrives.
        #expect(model.tabs == [.home, .library, .friends, .settings])
        #expect(!model.tabsKnown)
        let running = Task { await model.start() }
        defer { running.cancel() }
        leaderboards.setFeatures(LeaderboardFeatures(known: true, enabled: true, extended: false, reports: false))
        #expect(await eventually { model.tabs == AppTab.allCases && model.tabsKnown })
        leaderboards.setFeatures(LeaderboardFeatures(known: true, enabled: false, extended: false, reports: false))
        #expect(await eventually { model.tabs == [.home, .library, .friends, .settings] })
    }

    @Test func offlineShowsOnlyAfterTheGraceAndHidesAtOnce() async throws {
        let network = FakeNetworkMonitor(online: true)
        let model = AppShellModel(dependencies: dependencies(networkMonitor: network), offlineGrace: .milliseconds(300))
        let running = Task { await model.start() }
        defer { running.cancel() }
        try await Task.sleep(for: .milliseconds(50))
        network.setOnline(false)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!model.offline)
        #expect(await eventually { model.offline })
        network.setOnline(true)
        #expect(await eventually { !model.offline })
    }

    @Test func aBlipShorterThanTheGraceNeverShows() async throws {
        let network = FakeNetworkMonitor(online: true)
        let model = AppShellModel(dependencies: dependencies(networkMonitor: network), offlineGrace: .milliseconds(300))
        let running = Task { await model.start() }
        defer { running.cancel() }
        try await Task.sleep(for: .milliseconds(50))
        network.setOnline(false)
        try await Task.sleep(for: .milliseconds(100))
        network.setOnline(true)
        try await Task.sleep(for: .milliseconds(400))
        #expect(!model.offline)
    }

    @Test func foregroundRefreshesTheNotificationsCountAndTheChats() async {
        let notifications = CountingNotifications()
        let official = ForegroundOfficialChat()
        let model = AppShellModel(dependencies: dependencies(officialChat: official, notifications: notifications))
        model.setForeground(true)
        #expect(await eventually { notifications.refreshes == 1 })
        model.setForeground(false)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(notifications.refreshes == 1)
        #expect(official.foregrounds == [true, false])
    }
}

@Suite struct TabNavigationTests {
    private let start = ContinuousClock.now
    private func at(_ millis: Int) -> ContinuousClock.Instant { start.advanced(by: .milliseconds(millis)) }

    @Test func tappingAnotherTabKeepsEachStack() {
        var navigation = TabNavigation()
        navigation.push(.search, on: .home, now: at(0))
        navigation.tapTab(.library)
        #expect(navigation.tab == .library)
        navigation.tapTab(.home)
        #expect(navigation.path(.home) == [.search])
    }

    @Test func reselectPopsToRootThenScrollsToTop() {
        var navigation = TabNavigation()
        navigation.push(.search, on: .home, now: at(0))
        navigation.tapTab(.home)
        #expect(navigation.path(.home).isEmpty)
        #expect(navigation.reselect(.home).count == 0)
        navigation.tapTab(.home)
        #expect(navigation.reselect(.home).count == 1)
        #expect(navigation.reselect(.library).count == 0)
    }

    /// Android's `LocalTabReselects`: one emission per tap on the selected tab's root, for that tab
    /// only. A tap that pops, a switch, a shortcut from content or a debug launch never scrolls.
    @Test func onlyATapOnTheSelectedRootCountsAsAReselect() {
        var navigation = TabNavigation()
        navigation.tapTab(.home)
        navigation.tapTab(.home)
        #expect(navigation.reselect(.home).count == 2)
        navigation.tapTab(.settings)
        #expect(navigation.reselect(.settings).count == 0, "switching isn't reselecting")
        navigation.tapTab(.settings)
        #expect(navigation.reselect(.settings).count == 1)
        #expect(navigation.reselect(.home).count == 2, "each tab counts its own")
        navigation.push(.blockedUsers, on: .settings, now: at(0))
        navigation.tapTab(.settings)
        #expect(navigation.reselect(.settings).count == 1, "the tap popped to the root")
        navigation.show(.library)
        navigation.reset(tab: .library, route: nil)
        #expect(navigation.reselect(.library).count == 0)
    }

    /// iOS spends a tap on the minimized tab bar on growing it back and reports no selection; the
    /// shell hands that tap over with the count it saw when the finger came down.
    @Test func aTapOnTheMinimizedBarAtTheRootIsAReselect() {
        var navigation = TabNavigation(tab: .settings)
        let before = navigation.reportedTaps
        navigation.tapMinimizedBar(reportedBefore: before)
        #expect(navigation.reselect(.settings).count == 1, "the first tap scrolls, as Android's does")
        navigation.tapTab(.settings)
        #expect(navigation.reselect(.settings).count == 2, "and the next one, now reported, scrolls again")
    }

    /// A tap iOS did report (a re-tap or a switch on the full bar) isn't counted twice.
    @Test func aReportedTapIsntCountedAgain() {
        var navigation = TabNavigation(tab: .home)
        var before = navigation.reportedTaps
        navigation.tapTab(.home)
        navigation.tapMinimizedBar(reportedBefore: before)
        #expect(navigation.reselect(.home).count == 1)
        before = navigation.reportedTaps
        navigation.tapTab(.library)
        navigation.tapMinimizedBar(reportedBefore: before)
        #expect(navigation.tab == .library)
        #expect(navigation.reselect(.library).count == 0, "a switch isn't a reselect")
    }

    /// On a pushed stack the minimized bar only grows back: no pop, no scroll.
    @Test func aTapOnTheMinimizedBarOverAPushedScreenOnlyGrowsTheBar() {
        var navigation = TabNavigation(tab: .settings)
        navigation.push(.blockedUsers, on: .settings, now: at(0))
        navigation.tapMinimizedBar(reportedBefore: navigation.reportedTaps)
        #expect(navigation.path(.settings) == [.blockedUsers])
        #expect(navigation.reselect(.settings).count == 0)
    }

    @Test func everyReselectIsANewValue() {
        var navigation = TabNavigation()
        navigation.tapTab(.friends)
        var seen: Set<TabReselect> = [navigation.reselect(.friends)]
        for _ in 0..<3 {
            navigation.tapTab(.friends)
            seen.insert(navigation.reselect(.friends))
        }
        #expect(seen.count == 4)
    }

    /// Android's `popToOnce<TabsRoute>` then `currentTab = Friends`: the tab's section shows. The
    /// tab left keeps its stack, as iOS tabs do.
    @Test func showingATabFromContentShowsItsRootAndKeepsTheOtherStack() {
        var navigation = TabNavigation()
        navigation.push(.officialChat, on: .friends, now: at(0))
        navigation.tapTab(.home)
        navigation.push(.game(gameId: "steam:1"), on: .home, now: at(1_000))
        navigation.push(.profile(userId: "u-1"), on: .home, now: at(2_000))
        navigation.show(.friends)
        #expect(navigation.tab == .friends)
        #expect(navigation.path(.home) == [.game(gameId: "steam:1"), .profile(userId: "u-1")])
        #expect(navigation.path(.friends).isEmpty)
    }

    @Test func aSecondPushWithinTheSettleTimeIsDropped() {
        var navigation = TabNavigation()
        navigation.push(.game(gameId: "steam:1"), on: .home, now: at(0))
        navigation.push(.game(gameId: "steam:1"), on: .home, now: at(100))
        #expect(navigation.path(.home).count == 1)
        navigation.push(.game(gameId: "steam:2"), on: .home, now: at(1_000))
        #expect(navigation.path(.home).count == 2)
    }

    @Test func linkPushesAreGatedButPopsAlwaysGoThrough() {
        var navigation = TabNavigation()
        navigation.setPath([.search], on: .home, now: at(0))
        navigation.setPath([.search, .notifications], on: .home, now: at(100))
        #expect(navigation.path(.home) == [.search])
        navigation.setPath([], on: .home, now: at(150))
        #expect(navigation.path(.home).isEmpty)
    }

    /// `launchSingleTop`: the chat already on top isn't pushed again.
    @Test func chatsAreSingleTop() {
        let chat = AppRoute.conversation(friendId: "u-1", displayName: "Ana")
        var navigation = TabNavigation()
        navigation.push(chat, on: .friends, now: at(0))
        navigation.push(chat, on: .friends, now: at(1_000))
        #expect(navigation.path(.friends) == [chat])
        navigation.push(.profile(userId: "u-1"), on: .friends, now: at(2_000))
        navigation.push(chat, on: .friends, now: at(3_000))
        #expect(navigation.path(.friends).count == 3)
    }

    @Test func replaceTopSwapsTheScreenOnTop() {
        var navigation = TabNavigation()
        navigation.push(.game(gameId: "steam:1", fromSurprise: true), on: .home, now: at(0))
        navigation.replaceTop(.game(gameId: "steam:2", fromSurprise: true), on: .home, now: at(1_000))
        #expect(navigation.path(.home) == [.game(gameId: "steam:2", fromSurprise: true)])
    }

    @Test func backToGamePopsOnlyWhenTheScreenUnderIsThatGame() {
        let game = AppRoute.game(gameId: "steam:1")
        var navigation = TabNavigation()
        navigation.push(game, on: .home, now: at(0))
        navigation.push(.recompilation(objectId: "1", slug: "x"), on: .home, now: at(1_000))
        navigation.back(on: .home, to: { $0 == game }, orPush: game, now: at(2_000))
        #expect(navigation.path(.home) == [game])
        // One screen pushed: the one under it is the root, so the game is pushed.
        navigation.back(on: .home, to: { $0 == game }, orPush: game, now: at(3_000))
        #expect(navigation.path(.home) == [game, game])
    }

    @Test func aTappedPushShowsItsTabAndIsNeverDropped() {
        let chat = AppRoute.conversation(friendId: "u-1", displayName: "Ana")
        var navigation = TabNavigation()
        navigation.push(.search, on: .home, now: .now)
        navigation.open(chat, on: .friends)
        #expect(navigation.tab == .friends)
        #expect(navigation.path(.friends) == [chat])
        navigation.open(chat, on: .friends)
        #expect(navigation.path(.friends) == [chat])
        navigation.open(.notifications, on: .home)
        navigation.open(.notifications, on: .home)
        #expect(navigation.path(.home) == [.search, .notifications, .notifications])
    }

    @Test func rankingRemovedWhileSelectedFallsBackToHome() {
        var navigation = TabNavigation(tab: .ranking)
        let withoutRanking: [AppTab] = [.home, .library, .friends, .settings]
        navigation.keepSelection(in: withoutRanking, known: false)
        #expect(navigation.tab == .ranking)
        navigation.keepSelection(in: AppTab.allCases, known: true)
        #expect(navigation.tab == .ranking)
        navigation.keepSelection(in: withoutRanking, known: true)
        #expect(navigation.tab == .home)
    }

    @Test func restoresTheSavedTabWhenItIsOnTheBar() {
        var navigation = TabNavigation()
        navigation.restore(.ranking, in: [.home, .library, .friends, .settings])
        #expect(navigation.tab == .home)
        navigation.restore(.library, in: AppTab.allCases)
        #expect(navigation.tab == .library)
        #expect(navigation.reselect(.library).count == 0)
    }

    @Test func shownChangesWithEveryPush() {
        var navigation = TabNavigation()
        let root = navigation.shown
        navigation.push(.game(gameId: "steam:1"), on: .home, now: at(0))
        let first = navigation.shown
        navigation.push(.game(gameId: "steam:1"), on: .home, now: at(1_000))
        #expect(root.route == nil)
        #expect(first != navigation.shown)
        #expect(navigation.shown.depth == 2)
    }
}

@Suite struct ImagePrefetchURLsTests {
    private let api = URL(string: "https://api.example/")!

    @Test func ownPicturesThenCoversThenHeroesAndLogos() {
        var me = FakeData.profile(for: FakeData.me)
        me.backgroundUrl = "https://cdn/banner.jpg"
        let a = Game(id: "a", title: "A", coverUrl: "https://cdn/a-cover", heroUrl: "https://cdn/a-hero", logoUrl: "https://cdn/a-logo")
        let b = Game(id: "b", title: "B", coverUrl: "https://cdn/b-cover", heroUrl: nil, logoUrl: " ")
        let games = [a, b].map { LibraryGame(game: $0, playtimeMinutes: 0, lastPlayedAt: nil, achievementsUnlocked: 0, achievementsTotal: 0, isFavorite: false, collectionIds: []) }
        #expect(ImagePrefetchURLs.urls(games: games, me: me, apiURL: api) == [
            "https://api.example/avatars?seed=u-me",
            "https://cdn/banner.jpg",
            "https://cdn/a-cover",
            "https://cdn/b-cover",
            "https://cdn/a-hero",
            "https://cdn/a-logo",
        ])
    }

    /// Guests and the loading placeholder carry no friend code: their pictures aren't fetched.
    @Test func noFriendCodeSkipsOwnPictures() {
        var me = FakeData.profile(for: FakeData.me)
        me.friendCode = nil
        me.backgroundUrl = "https://cdn/banner.jpg"
        let game = LibraryGame(game: Game(id: "a", title: "A", coverUrl: "https://cdn/a"), playtimeMinutes: 0, lastPlayedAt: nil, achievementsUnlocked: 0, achievementsTotal: 0, isFavorite: false, collectionIds: [])
        #expect(ImagePrefetchURLs.urls(games: [game, game], me: me, apiURL: api) == ["https://cdn/a"])
    }

    @Test func updatesAreEmptyUnlessOnlineAndUnmetered() async {
        let network = FakeNetworkMonitor(online: true, unmetered: false)
        var updates = ImagePrefetchURLs.updates(dependencies: dependencies(networkMonitor: network)).makeAsyncIterator()
        let first = await updates.next()
        #expect(first == [])
        network.setOnline(false)
        let second = await updates.next()
        #expect(second == [])
    }

    @Test func updatesListTheLibraryOnWiFi() async {
        var updates = ImagePrefetchURLs.updates(dependencies: dependencies(networkMonitor: FakeNetworkMonitor(online: true, unmetered: true))).makeAsyncIterator()
        let urls = await updates.next() ?? []
        #expect(urls.contains(FakeData.witcher.coverUrl))
    }
}

@Suite struct ShellInsetsTests {
    /// Android's `bottomInset`: the bar's height on tabs, the navigation bar's on detail screens.
    @Test func restOnTheTabBarOnlyWhileItShows() {
        #expect(ShellInsets.resting(contentBottom: 83, windowBottom: 34) == .onTabBar)
        #expect(ShellInsets.resting(contentBottom: 34, windowBottom: 34) == .onSafeArea)
        // iPad's tab bar sits at the top: nothing at the bottom to rest on.
        #expect(ShellInsets.resting(contentBottom: 20, windowBottom: 20) == .onSafeArea)
        #expect(ShellInsets.onTabBar.banner > ShellInsets.onSafeArea.banner)
    }

    /// Android's `bottomInset + bannerHeight`: on the banner only while it shows.
    @Test func toastsStackOnTheBannerWhileOffline() {
        #expect(ShellInsets.onTabBar.toastBottom(offline: false, bannerHeight: 36) == 96)
        #expect(ShellInsets.onTabBar.toastBottom(offline: true, bannerHeight: 36) == 132)
        #expect(ShellInsets.onSafeArea.toastBottom(offline: true, bannerHeight: 36) == 44)
    }

    /// On a tab root the banner floats 62 pt over the home indicator, 13 pt over the bar's top
    /// edge (83 - 34 = 49 pt): the content clears 13 + 36.
    @Test func screensClearTheBannerOverTheTabBar() {
        let clearance = ShellInsets.bannerClearance(offline: true, keyboardShown: false, bannerHeight: 36, contentBottom: 83, windowBottom: 34)
        #expect(clearance == 49)
    }

    /// Chat, a screenshot's comments: the banner rests on the home indicator, and the screen's
    /// own bar (a `safeAreaBar` inside the clearance) rests on the banner.
    @Test func screensWithoutTheTabBarRestTheirBarOnTheBanner() {
        let clearance = ShellInsets.bannerClearance(offline: true, keyboardShown: false, bannerHeight: 36, contentBottom: 34, windowBottom: 34)
        #expect(clearance == ShellInsets.onSafeArea.banner + 36)
        // iPad's tab bar is at the top: the same.
        #expect(ShellInsets.bannerClearance(offline: true, keyboardShown: false, bannerHeight: 36, contentBottom: 20, windowBottom: 20) == 44)
    }

    @Test func noClearanceOnlineOrWithTheKeyboardUp() {
        #expect(ShellInsets.bannerClearance(offline: false, keyboardShown: false, bannerHeight: 36, contentBottom: 83, windowBottom: 34) == 0)
        // The banner stays behind the keyboard; a composer rides on the keyboard as usual.
        #expect(ShellInsets.bannerClearance(offline: true, keyboardShown: true, bannerHeight: 36, contentBottom: 34, windowBottom: 34) == 0)
        // Not measured yet.
        #expect(ShellInsets.bannerClearance(offline: true, keyboardShown: false, bannerHeight: 0, contentBottom: 83, windowBottom: 34) == 0)
    }

    @Test func clearanceRoundsUpToWholePoints() {
        #expect(ShellInsets.bannerClearance(offline: true, keyboardShown: false, bannerHeight: 35.33, contentBottom: 34, windowBottom: 34) == 44)
    }
}

@Suite struct AccountDefaultTests {
    /// Android's `compositionLocalOf { AccountAccess(signedIn = true, signIn = {}) }`.
    @Test func outsideTheShellTheAccountIsSignedIn() {
        #expect(EnvironmentValues().account.signedIn)
    }
}
