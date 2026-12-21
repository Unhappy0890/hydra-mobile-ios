import Foundation
import HydraData
import HydraModel
import HydraUI
import Testing
@testable import SettingsFeature

private struct Boom: Error {}

private final class StubSettings: SettingsRepository, @unchecked Sendable {
    var blocked: Result<[BlockedUser], Boom> = .success([])
    var unblockResult = true
    var gate: (@Sendable () async -> Void)?
    var giftCalls = 0
    var blockedCalls = 0
    var refreshes = 0
    private let inner = FakeSettingsRepository()

    func settings() -> AsyncStream<UserSettings> { inner.settings() }
    func refreshAccount() async throws { refreshes += 1 }
    func setProfileVisibility(visibility: ProfileVisibility) async throws -> Bool { try await inner.setProfileVisibility(visibility: visibility) }
    func setSouvenirsVisibility(visibility: ProfileVisibility) async throws -> Bool { throw Boom() }
    func setScreenshotsVisibility(visibility: ProfileVisibility) async throws -> Bool { true }
    func setScreenshotCommentsPolicy(policy: CommentsPolicy) async throws -> Bool { true }
    func setAllowCloudGifts(allow: Bool) async throws -> Bool {
        giftCalls += 1
        await gate?()
        return true
    }
    func blockedUsers() async throws -> [BlockedUser] {
        blockedCalls += 1
        return try blocked.get()
    }
    func unblock(userId: String) async throws -> Bool { unblockResult }
}

private func user(_ id: String) -> BlockedUser {
    BlockedUser(user: UserSummary(id: id, displayName: "User \(id)", avatarUrl: nil, isCloudSubscriber: false), blockedAt: 1_000)
}

@MainActor
private func makeModel(
    _ settings: any SettingsRepository = FakeSettingsRepository(),
    session: any SessionRepository = FakeSessionRepository(),
    displayPreferences: any DisplayPreferencesRepository = PreferencesDisplayRepository(store: InMemoryKeyValueStore()),
    profile: any ProfileRepository = FakeProfileRepository(),
    network: any NetworkMonitor = FakeNetworkMonitor()
) -> SettingsViewModel {
    SettingsViewModel(
        settingsRepository: settings, sessionRepository: session, displayPreferences: displayPreferences,
        profileRepository: profile, screenshotsRepository: FakeScreenshotsRepository(), networkMonitor: network
    )
}

private final class BadgeProfile: ProfileRepository, @unchecked Sendable {
    private let base = FakeProfileRepository()
    var badges: Set<String>?
    private(set) var loads = 0

    init(_ badges: Set<String>?) { self.badges = badges }

    func badgeNames() async throws -> Set<String>? {
        loads += 1
        return badges
    }

    func me() -> AsyncStream<UserProfile> { base.me() }
    func profile(userId: String) -> AsyncThrowingStream<UserProfile, any Error> { base.profile(userId: userId) }
    func libraryPage(userId: String, sort: ProfileLibrarySort, platform: ProfileLibraryPlatform, skip: Int, take: Int) async throws -> ProfileLibraryPage {
        try await base.libraryPage(userId: userId, sort: sort, platform: platform, skip: skip, take: take)
    }
    func souvenirPage(userId: String, sort: SouvenirSort, skip: Int, take: Int) async throws -> SouvenirPage {
        try await base.souvenirPage(userId: userId, sort: sort, skip: skip, take: take)
    }
    func friendPage(userId: String, skip: Int, take: Int) async throws -> FriendPage { try await base.friendPage(userId: userId, skip: skip, take: take) }
    func toggleSouvenirLike(ownerId: String, souvenirId: String) async throws -> Bool { true }
    func reportUser(userId: String, reason: ReportReason, description: String) async throws -> Bool { true }
    func reportSouvenir(ownerId: String, souvenirId: String, reason: ReportReason, description: String) async throws -> Bool { true }
    func setSouvenirVisibility(souvenirId: String, visibility: ProfileVisibility) async throws -> Bool { true }
    func deleteSouvenir(souvenirId: String) async throws -> Bool { true }
    func updateProfileDetails(displayName: String?, bio: String?) async throws -> ProfileEditResult { try await base.updateProfileDetails(displayName: displayName, bio: bio) }
    func uploadProfileImage(bytes: Data, mimeType: String) async throws -> ProfileEditResult { try await base.uploadProfileImage(bytes: bytes, mimeType: mimeType) }
    func uploadBanner(bytes: Data, mimeType: String) async throws -> ProfileEditResult { try await base.uploadBanner(bytes: bytes, mimeType: mimeType) }
    func removeBanner() async throws -> ProfileEditResult { try await base.removeBanner() }
}

@MainActor
private func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
    for _ in 0..<200 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

/// A signed-in session whose account pages exist, unlike `FakeSessionRepository`'s.
private final class AccountPagesSession: SessionRepository, @unchecked Sendable {
    private let inner = FakeSessionRepository()
    var signedIn: AsyncStream<Bool> { inner.signedIn }
    var currentSignedIn: Bool { inner.currentSignedIn }
    var restored: AsyncStream<Bool> { inner.restored }
    func signInURL(language: String) -> URL { inner.signInURL(language: language) }
    func accountUpdateURL(page: AccountPage, language: String) async -> URL? {
        URL(string: "https://auth.hydralauncher.gg\(page.path)?lng=\(language)&token=t")
    }
    func isAccountUpdatedCallback(_ url: String) -> Bool { url.hasPrefix("hydralauncher://update-account") }
    func isSignInHost(_ host: String) -> Bool { true }
    func isAuthCallback(_ url: String) -> Bool { false }
    func completeSignIn(callbackURL: String) async -> Bool { false }
    func signOut() async { await inner.signOut() }
}

/// The browser sheet, finishing however the test says.
@MainActor
private final class StubAuthenticator: WebAuthenticator {
    var result: Result<URL, any Error>
    private(set) var opened: [URL] = []
    init(_ result: Result<URL, any Error>) { self.result = result }
    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        opened.append(url)
        return try result.get()
    }
}

private func firstEvent<E: Sendable>(_ stream: AsyncStream<E>) async -> E? {
    for await event in stream { return event }
    return nil
}

@MainActor
@Suite struct SettingsViewModelTests {
    @Test func combinesSourcesIntoSuccess() async throws {
        let model = makeModel()
        #expect(model.state == .loading)
        let task = Task { await model.start() }
        for _ in 0..<200 where model.state == .loading { try await Task.sleep(for: .milliseconds(10)) }
        task.cancel()
        guard case let .success(state) = model.state else {
            Issue.record("not loaded")
            return
        }
        #expect(state.signedIn)
        #expect(state.settings.username == "player.one")
        #expect(state.screenshotsEnabled)
    }

    @Test func pickingAnIconSavesIt() {
        let preferences = PreferencesDisplayRepository(store: InMemoryKeyValueStore())
        makeModel(displayPreferences: preferences).setAppIcon(.graphite)
        #expect(preferences.currentPreferences.appIcon == .graphite)
    }

    @Test func badgeNamesLoadForTheSignedInAccount() async {
        let model = makeModel(profile: BadgeProfile(["TESTER_NEO"]))
        let task = Task { await model.start() }
        defer { task.cancel() }
        #expect(await eventually { model.badgeNames == ["TESTER_NEO"] })
    }

    @Test func aGuestHasNoBadges() async throws {
        let profile = BadgeProfile(["TESTER_NEO"])
        let model = makeModel(session: FakeSessionRepository(signedIn: false), profile: profile)
        let task = Task { await model.start() }
        defer { task.cancel() }
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.badgeNames.isEmpty)
        #expect(profile.loads == 0)
    }

    @Test func badgeNamesThatFailToLoadKeepTheLastOnes() async throws {
        let profile = BadgeProfile(["HYDRA_2026_RECAP"])
        let network = FakeNetworkMonitor()
        let model = makeModel(profile: profile, network: network)
        let task = Task { await model.start() }
        defer { task.cancel() }
        #expect(await eventually { model.badgeNames == ["HYDRA_2026_RECAP"] })
        profile.badges = nil
        network.setOnline(false)
        #expect(await eventually { profile.loads >= 2 })
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.badgeNames == ["HYDRA_2026_RECAP"])
    }

    @Test func aLockedTapRechecksBadgesOnlyForBadgeIcons() async {
        let profile = BadgeProfile([])
        let model = makeModel(profile: profile)
        let task = Task { await model.start() }
        defer { task.cancel() }
        #expect(await eventually { profile.loads == 1 })

        model.recheckAccess(.cloud)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(profile.loads == 1)

        profile.badges = ["TESTER_NEO"]
        model.recheckAccess(.neo)
        #expect(await eventually { model.badgeNames == ["TESTER_NEO"] })
        #expect(profile.loads == 2)
    }

    @Test func saveReportsResult() async {
        let model = makeModel()
        await model.setProfileVisibility(.private)
        #expect(await firstEvent(model.events()) == .saved(true))
    }

    @Test func saveFailureReportsNotSaved() async {
        let model = makeModel(StubSettings())
        await model.setSouvenirsVisibility(.public)
        #expect(await firstEvent(model.events()) == .saved(false))
    }

    @Test func cloudGiftsIgnoresASecondRequestWhileSaving() async {
        let stub = StubSettings()
        let (gate, release) = AsyncStream<Void>.makeStream()
        stub.gate = { for await _ in gate { return } }
        let model = makeModel(stub)
        let first = Task { await model.setAllowCloudGifts(false) }
        await Task.yield()
        for _ in 0..<50 where stub.giftCalls == 0 { await Task.yield() }
        await model.setAllowCloudGifts(true)
        #expect(stub.giftCalls == 1)
        release.yield()
        await first.value
    }

    @Test func accountPageWithoutPresenterFails() async {
        let model = makeModel()
        await model.openAccountPage(.email, using: nil)
        #expect(await firstEvent(model.events()) == .accountPageFailed)
    }

    @Test func accountPageThatFinishesRefreshesAndConfirms() async {
        let settings = StubSettings()
        let model = makeModel(settings, session: AccountPagesSession())
        let browser = StubAuthenticator(.success(URL(string: "hydralauncher://update-account")!))
        let presenter = SignInPresenter(session: AccountPagesSession(), authenticator: browser, language: { "en" })
        await model.openAccountPage(.email, using: presenter)
        #expect(browser.opened.first?.query?.contains("lng=en") == true)
        #expect(settings.refreshes == 1)
        #expect(await firstEvent(model.events()) == .accountUpdated)
    }

    @Test func deletingTheAccountRefreshesWithoutConfirming() async {
        let settings = StubSettings()
        let model = makeModel(settings)
        let browser = StubAuthenticator(.success(URL(string: "hydralauncher://update-account")!))
        let presenter = SignInPresenter(session: AccountPagesSession(), authenticator: browser, language: { "en" })
        await model.openAccountPage(.delete, using: presenter)
        #expect(settings.refreshes == 1)
        // Android sends no "Account data updated" for Delete: the next event is the save below.
        await model.setProfileVisibility(.public)
        #expect(await firstEvent(model.events()) == .saved(true))
    }

    @Test func closingTheAccountPageDoesNothing() async {
        let settings = StubSettings()
        let model = makeModel(settings)
        let presenter = SignInPresenter(session: AccountPagesSession(), authenticator: StubAuthenticator(.failure(CancellationError())), language: { "en" })
        await model.openAccountPage(.password, using: presenter)
        #expect(settings.refreshes == 0)
        await model.setProfileVisibility(.public)
        #expect(await firstEvent(model.events()) == .saved(true))
    }

    /// A page that stopped listening (a pushed screen covered it, another tab was picked) still
    /// hears what happens after it comes back.
    @Test func eventsReachAPageThatListensAgain() async throws {
        let model = makeModel()
        let first = Task { for await _ in model.events() {} }
        try await Task.sleep(for: .milliseconds(20))
        first.cancel()
        await first.value
        await model.setProfileVisibility(.friendsOnly)
        #expect(await firstEvent(model.events()) == .saved(true))
        await model.setProfileVisibility(.private)
        #expect(await firstEvent(model.events()) == .saved(true))
    }

    @Test func eventMessagesAreAndroidsCopy() {
        #expect(SettingsEvent.saved(true).message == "Settings saved")
        #expect(SettingsEvent.saved(false).message == "Couldn't save that. Try again.")
        #expect(SettingsEvent.accountUpdated.message == "Account data updated successfully")
        #expect(SettingsEvent.accountPageFailed.message == "Couldn't open this page. Sign in again and retry.")
    }
}

@MainActor
@Suite struct BlockedUsersViewModelTests {
    @Test func loadsUsers() async {
        let stub = StubSettings()
        stub.blocked = .success([user("a")])
        let model = BlockedUsersViewModel(settingsRepository: stub)
        await model.load()
        #expect(model.state == .success(users: [user("a")]))
    }

    @Test func loadFailureThenRetry() async {
        let stub = StubSettings()
        stub.blocked = .failure(Boom())
        let model = BlockedUsersViewModel(settingsRepository: stub)
        await model.load()
        #expect(model.state == .error)
        stub.blocked = .success([])
        await model.load()
        #expect(model.state == .success(users: []))
    }

    @Test func unblockRemovesTheUser() async {
        let stub = StubSettings()
        stub.blocked = .success([user("a"), user("b")])
        let model = BlockedUsersViewModel(settingsRepository: stub)
        await model.load()
        await model.unblock(user("a"))
        #expect(model.state == .success(users: [user("b")]))
        #expect(await firstEvent(model.events()) == .unblocked(displayName: "User a"))
    }

    @Test func failedUnblockKeepsTheUser() async {
        let stub = StubSettings()
        stub.blocked = .success([user("a")])
        stub.unblockResult = false
        let model = BlockedUsersViewModel(settingsRepository: stub)
        await model.load()
        await model.unblock(user("a"))
        #expect(model.state == .success(users: [user("a")]))
        #expect(await firstEvent(model.events()) == .unblockFailed)
    }

    @Test func loadsOnceUnlessRetried() async {
        let stub = StubSettings()
        stub.blocked = .success([user("a")])
        let model = BlockedUsersViewModel(settingsRepository: stub)
        await model.start()
        await model.start()
        #expect(stub.blockedCalls == 1)
        await model.load()
        #expect(stub.blockedCalls == 2)
    }

    @Test func unblockToastReachesTheScreenAfterItCameBack() async throws {
        let stub = StubSettings()
        stub.blocked = .success([user("a")])
        let model = BlockedUsersViewModel(settingsRepository: stub)
        await model.start()
        let left = Task { for await _ in model.events() {} }
        try await Task.sleep(for: .milliseconds(20))
        left.cancel()
        await left.value
        await model.unblock(user("a"))
        #expect(await firstEvent(model.events()) == .unblocked(displayName: "User a"))
    }

    @Test func messages() {
        #expect(BlockedUsersEvent.unblocked(displayName: "Dan").message == "Dan is unblocked")
        #expect(BlockedUsersEvent.unblockFailed.message == "Couldn't unblock. Try again.")
    }
}

@Suite struct PresentationTests {
    @Test func cloudSubtitle() {
        let render: (Date) -> String = { _ in "D" }
        #expect(CloudSummary.subtitle(nil, formatDate: render) == "Not subscribed")
        #expect(CloudSummary.subtitle(CloudSubscription(expiresAt: 0, active: true, renewing: true), formatDate: render) == "Renews on D")
        #expect(CloudSummary.subtitle(CloudSubscription(expiresAt: 0, active: true, renewing: false), formatDate: render) == "Active until D")
        #expect(CloudSummary.subtitle(CloudSubscription(expiresAt: 0, active: false, renewing: false), formatDate: render) == "Expired on D")
    }

    @Test func sectionTitlesAndAccountRequirement() {
        #expect(SettingsSection.allCases.map(\.title) == ["Account", "Privacy", "Content", "Hydra Classics", "App"])
        #expect(SettingsSection.allCases.filter(\.needsAccount) == [.account, .privacy])
    }

    @Test func labels() {
        #expect(CommentsPolicy.allCases.map(\.label) == ["Everyone", "Friends only", "Nobody"])
        #expect(TrailerAutoplay.allCases.map(\.label) == ["Off", "On Wi-Fi only", "Always"])
        #expect(AccountPage.allCases.map(\.title) == ["Update email", "Update password", "Delete account"])
    }

    @Test func appIconCopyIsAndroids() {
        #expect(
            AppIcon.allCases.map(\.label)
                == ["Default", "Hydra", "Graphite", "Bone", "Christmas", "Cloud", "Cloud teal", "Cloud Desktop", "Neo", "Recap 2026"]
        )
        #expect(AppIcon.allCases.map { $0.lock?.reason } == [
            nil, nil, nil, nil, nil,
            "Available to Cloud members", "Available to Cloud members", "Available to Cloud members",
            "For players with the Neo tester badge", "For players with the Recap 2026 badge",
        ])
        #expect(AppIcon.graphite.accessibilityDescription(selected: true, lock: nil) == "Graphite, selected")
        #expect(AppIcon.bone.accessibilityDescription(selected: false, lock: nil) == "Bone")
        #expect(AppIcon.neo.accessibilityDescription(selected: false, lock: .neo) == "Neo, locked, For players with the Neo tester badge")
    }

    private func languageName(_ preferences: String...) -> String {
        appLanguageName(preferences: preferences, localizations: ["en", "pt-BR", "ru", "es"])
    }

    @Test func languageRowNamesTheAppLanguageInItself() {
        #expect(languageName("en") == "English")
        #expect(languageName("pt-BR") == "Português (Brasil)")
        #expect(languageName("ru") == "Русский")
        #expect(languageName("es") == "Español")
    }

    @Test func aLanguageTheAppDoesNotShipFallsBackToEnglish() {
        #expect(languageName("de-DE") == "English")
        #expect(languageName("de-DE", "ru-RU") == "Русский")
    }

    @Test func regionsMatchTheShippedLanguage() {
        #expect(languageName("pt-PT") == "Português (Brasil)")
        #expect(languageName("en-GB") == "English")
        #expect(languageName("es-MX") == "Español")
    }
}
