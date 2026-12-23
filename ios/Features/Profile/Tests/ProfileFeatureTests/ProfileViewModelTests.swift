import Foundation
import Testing
import HydraData
import HydraModel
@testable import ProfileFeature

@MainActor
struct ProfileViewModelTests {
    private struct Rig {
        let model: ProfileViewModel
        let profile: ScriptedProfileRepository
        let friends: FakeFriendsRepository
        let network: FakeNetworkMonitor
        let library: FakeLibraryRepository
        let screenshots: FakeScreenshotsRepository
    }

    private func rig(
        _ userId: String = FakeData.ana.id,
        online: Bool = true,
        profile: ScriptedProfileRepository = ScriptedProfileRepository(),
        store: InMemoryKeyValueStore = InMemoryKeyValueStore(),
        cloud: Bool = true
    ) async -> Rig {
        let friends = FakeFriendsRepository()
        let network = FakeNetworkMonitor(online: online)
        let library = FakeLibraryRepository()
        let screenshots = FakeScreenshotsRepository(screenshots: FakeData.screenshots, comments: [:])
        let model = ProfileViewModel(
            userId: userId,
            profile: profile,
            friends: friends,
            library: library,
            catalogue: FakeCatalogueRepository(),
            networkMonitor: network,
            screenshots: screenshots,
            cloud: FakeCloudRepository(active: cloud),
            settings: FakeSettingsRepository(),
            displayPreferences: PreferencesDisplayRepository(store: store)
        )
        Task { await model.start() }
        await until { model.uiState != .loading }
        await model.settle()
        return Rig(model: model, profile: profile, friends: friends, network: network, library: library, screenshots: screenshots)
    }

    // MARK: Loading

    @Test func loadsSomeonesProfile() async {
        let rig = await rig()
        #expect(rig.model.uiState.profile?.user.id == FakeData.ana.id)
        #expect(rig.model.uiState.profile?.relation == .friends)
    }

    @Test func comingBackToTheProfileKeepsWhatItLoaded() async {
        let rig = await rig()
        let games = rig.model.library.games
        // The screen's task stops while a pushed screen covers it and runs again on the way back.
        let covered = Task { await rig.model.start() }
        covered.cancel()
        await covered.value
        let back = Task { await rig.model.start() }
        await rig.model.settle()
        #expect(rig.model.uiState.profile?.user.id == FakeData.ana.id)
        #expect(rig.profile.profileCalls.withLock { $0 } == 1)
        #expect(rig.profile.libraryCalls.withLock { $0 } == 1)
        #expect(rig.model.library.games == games)
        back.cancel()
    }

    @Test func anUnknownUserIsNotFound() async {
        let rig = await rig("u-nobody")
        #expect(rig.model.uiState == .notFound)
    }

    @Test func aFailedLoadShowsTheErrorUntilRetried() async {
        let profile = ScriptedProfileRepository()
        profile.failProfile(times: 1)
        let rig = await rig(profile: profile)
        #expect(rig.model.uiState == .error)
        rig.model.retry()
        await until { rig.model.uiState.profile != nil }
        #expect(rig.model.uiState.profile?.user.id == FakeData.ana.id)
    }

    @Test func aFailedQuietRefreshKeepsWhatShows() async {
        let profile = ScriptedProfileRepository()
        let rig = await rig(profile: profile)
        profile.failProfile(times: 1)
        await rig.model.refresh()
        #expect(rig.model.uiState.profile?.user.id == FakeData.ana.id)
        #expect(!rig.model.refreshing)
    }

    @Test func aCancelledRefreshStillWaitsForTheProfile() async {
        let profile = ScriptedProfileRepository()
        let rig = await rig(profile: profile)
        profile.holdProfile(true)
        var returned = false
        let refresh = Task {
            await rig.model.refresh()
            returned = true
        }
        await until { rig.model.refreshing }
        refresh.cancel()
        let timeForAnEarlyReturn: Duration = .milliseconds(200)
        try? await Task.sleep(for: timeForAnEarlyReturn)
        #expect(rig.model.refreshing)
        #expect(!returned)

        profile.holdProfile(false)
        rig.model.retry()
        await refresh.value
        #expect(!rig.model.refreshing)
    }

    @Test func theRoutesNameShowsWhileLoading() {
        let dependencies = HydraDependencies.fake()
        let model = ProfileViewModel(
            userId: FakeData.ana.id, displayName: "Ana", avatarURL: nil, isCloudSubscriber: false, souvenirId: nil, dependencies: dependencies
        )
        #expect(model.uiState == .loading)
        #expect(model.preview?.displayName == "Ana")
    }

    // MARK: Library

    @Test func yourLibraryLoadsInPlayedOrder() async {
        let rig = await rig(FakeData.me.id)
        let expected = FakeData.libraryGames.sorted { ($0.lastPlayedAt ?? 0) > ($1.lastPlayedAt ?? 0) }.map(\.game.id)
        #expect(rig.model.library.games.map(\.game.id) == expected)
        #expect(rig.model.library.total == FakeData.libraryGames.count)
        #expect(rig.model.library.endReached)
    }

    @Test func sortingTheLibraryReloadsIt() async {
        let rig = await rig(FakeData.me.id)
        rig.model.setLibrarySort(.playtime)
        #expect(rig.model.library.loading)
        await rig.model.settle()
        #expect(rig.model.library.sort == .playtime)
        #expect(rig.model.library.games.map(\.playtimeMinutes) == FakeData.libraryGames.map(\.playtimeMinutes).sorted(by: >))
    }

    @Test func theClassicsFilterShowsOnlyClassics() async {
        let rig = await rig(FakeData.me.id)
        rig.model.setLibraryPlatform(.classics)
        await rig.model.settle()
        #expect(!rig.model.library.games.isEmpty)
        #expect(rig.model.library.games.allSatisfy { $0.isClassic })
    }

    @Test func aFailedLibraryPageCanBeRetried() async {
        let profile = ScriptedProfileRepository()
        profile.fail(.library)
        let rig = await rig(FakeData.me.id, profile: profile)
        #expect(rig.model.library.failed)
        #expect(rig.model.library.games.isEmpty)
        profile.fail(.library, false)
        rig.model.loadMoreLibrary()
        await rig.model.settle()
        #expect(!rig.model.library.failed)
        #expect(rig.model.library.games.count == FakeData.libraryGames.count)
    }

    @Test func pinningAGameSaysSoAndReloads() async throws {
        let rig = await rig(FakeData.me.id)
        let game = try #require(rig.model.library.games.first { !$0.isPinned })
        rig.model.togglePinned(game)
        await rig.model.settle()
        #expect(rig.model.takeEvents() == [.gamePinned])
    }

    // MARK: Souvenirs

    @Test func yourSouvenirsComeWithTheProfile() async {
        let rig = await rig(FakeData.me.id)
        #expect(rig.model.souvenirs.souvenirs.map(\.id) == [FakeProfileRepository.sampleSouvenir.id])
        #expect(rig.model.souvenirs.total == 1)
        #expect(rig.model.souvenirs.nextSkip == nil)
    }

    @Test func aFailedSouvenirSortPutsTheListBack() async {
        let profile = ScriptedProfileRepository()
        let rig = await rig(FakeData.me.id, profile: profile)
        profile.fail(.souvenirPage)
        rig.model.setSouvenirSort(.oldest)
        #expect(rig.model.souvenirs.loading)
        #expect(rig.model.souvenirs.souvenirs.isEmpty)
        await rig.model.settle()
        #expect(rig.model.souvenirs.sort == .recent)
        #expect(rig.model.souvenirs.souvenirs.map(\.id) == [FakeProfileRepository.sampleSouvenir.id])
        #expect(!rig.model.souvenirs.loading)
        #expect(rig.model.takeEvents() == [.souvenirsLoadFailed])
    }

    @Test func aSouvenirLikeShowsAtOnceAndIsTakenBackWhenRefused() async {
        let profile = ScriptedProfileRepository()
        let rig = await rig(FakeData.me.id, profile: profile)
        let souvenir = FakeProfileRepository.sampleSouvenir
        profile.fail(.souvenirLike)
        rig.model.toggleSouvenirLike(souvenir)
        #expect(rig.model.souvenirs.souvenirs.first?.likedByMe == true)
        #expect(rig.model.souvenirs.souvenirs.first?.likes == souvenir.likes + 1)
        await rig.model.settle()
        #expect(rig.model.souvenirs.souvenirs.first?.likedByMe == false)
        #expect(rig.model.souvenirs.souvenirs.first?.likes == souvenir.likes)
        #expect(rig.model.takeEvents() == [.likeFailed])
    }

    @Test func likingOfflineSaysSo() async {
        let rig = await rig(FakeData.me.id, online: false)
        rig.model.toggleSouvenirLike(FakeProfileRepository.sampleSouvenir)
        #expect(rig.model.souvenirs.souvenirs.first?.likedByMe == false)
        #expect(rig.model.takeEvents() == [.offline])
    }

    @Test func deletingASouvenirTakesItOff() async {
        let rig = await rig(FakeData.me.id)
        rig.model.deleteSouvenir(FakeProfileRepository.sampleSouvenir)
        await rig.model.settle()
        #expect(rig.model.souvenirs.souvenirs.isEmpty)
        #expect(rig.model.souvenirs.total == 0)
        #expect(rig.model.takeEvents().contains(.souvenirDeleted))
    }

    @Test func changingASouvenirsVisibilityKeepsIt() async {
        let rig = await rig(FakeData.me.id)
        rig.model.setSouvenirVisibility(FakeProfileRepository.sampleSouvenir, .private)
        #expect(rig.model.souvenirs.souvenirs.first?.visibility == .private)
        await rig.model.settle()
        #expect(rig.model.souvenirs.souvenirs.first?.visibility == .private)
        #expect(rig.model.takeEvents() == [.souvenirVisibilityChanged])
    }

    // MARK: Souvenir notice

    @Test func yourNonPublicSouvenirsGetANoticeUntilDismissed() async {
        let store = InMemoryKeyValueStore()
        let rig = await rig(FakeData.me.id, store: store)
        await until { rig.model.souvenirNotice != nil }
        #expect(rig.model.souvenirNotice == .friendsOnly)
        rig.model.dismissSouvenirNotice()
        #expect(rig.model.souvenirNotice == nil)

        let again = await self.rig(FakeData.me.id, store: store)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(again.model.souvenirNotice == nil)
    }

    @Test func noSouvenirNoticeWithoutCloudOrOnSomeoneElse() async {
        let noCloud = await rig(FakeData.me.id, cloud: false)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(noCloud.model.souvenirNotice == nil)
        let other = await rig()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(other.model.souvenirNotice == nil)
    }

    // MARK: Screenshots

    @Test func screenshotsLoadForTheOwner() async {
        let rig = await rig(FakeData.me.id)
        await until { rig.model.screenshots.loaded }
        #expect(rig.model.screenshots.screenshots.map(\.id) == ["s-1"])
        #expect(rig.model.screenshots.total == 1)
    }

    @Test func likingAScreenshotFollowsTheAnswer() async throws {
        let rig = await rig(FakeData.ana.id)
        await until { rig.model.screenshots.loaded }
        let shot = try #require(rig.model.screenshots.screenshots.first)
        rig.model.toggleScreenshotLike(shot)
        #expect(rig.model.screenshots.screenshots.first?.likedByMe == true)
        await rig.model.settle()
        #expect(rig.model.screenshots.screenshots.first?.likedByMe == true)
        #expect(rig.model.screenshots.screenshots.first?.likes == shot.likes + 1)
        #expect(rig.model.events.isEmpty)
    }

    @Test func aPrivateProfileLoadsNoScreenshots() async {
        var locked = FakeData.profile(for: FakeData.stranger, relation: .unrelated)
        locked.isPrivate = true
        let profile = ScriptedProfileRepository(base: FakeProfileRepository(profiles: [locked]))
        let rig = await rig(FakeData.stranger.id, profile: profile)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(rig.model.screenshots.screenshots.isEmpty)
        #expect(!rig.model.screenshots.loading)
        #expect(rig.model.library.games.isEmpty)
    }

    // MARK: Friend requests

    @Test func friendActionsOfflineSaySo() async {
        let rig = await rig(FakeData.stranger.id, online: false)
        rig.model.sendRequest()
        await rig.model.settle()
        #expect(rig.model.takeEvents() == [.offline])
    }

    @Test func aRequestCanBeSentAndCancelled() async {
        let rig = await rig(FakeData.stranger.id)
        // Dan's own request to you would be cancelled instead of yours; refuse it first.
        rig.model.refuseRequest()
        await rig.model.settle()
        rig.model.sendRequest()
        await rig.model.settle()
        rig.model.cancelRequest()
        await rig.model.settle()
        #expect(rig.model.takeEvents() == [.requestRefused, .requestSent, .requestCancelled])
    }

    @Test func aReceivedRequestCanBeAccepted() async {
        let rig = await rig(FakeData.stranger.id)
        rig.model.acceptRequest()
        await rig.model.settle()
        #expect(rig.model.takeEvents() == [.requestAccepted])
        var friends: [Friend] = []
        for await list in rig.friends.friends() {
            friends = list
            break
        }
        #expect(friends.contains { $0.user.id == FakeData.stranger.id })
    }

    @Test func acceptingWithoutARequestFails() async {
        let rig = await rig(FakeData.ana.id)
        rig.model.acceptRequest()
        await rig.model.settle()
        #expect(rig.model.takeEvents() == [.friendActionFailed])
    }

    @Test func undoingAFriendshipAndBlocking() async {
        let rig = await rig(FakeData.ana.id)
        rig.model.undoFriendship()
        await rig.model.settle()
        #expect(rig.model.takeEvents() == [.friendshipRemoved])

        let other = await self.rig(FakeData.bruno.id)
        other.model.blockUser()
        await other.model.settle()
        #expect(other.model.takeEvents() == [.userBlocked])
    }

    // MARK: Reports

    @Test func reportingAProfile() async {
        let rig = await rig(FakeData.stranger.id)
        rig.model.reportUser(.spam, "Spam links")
        await rig.model.settle()
        #expect(rig.model.takeEvents() == [.profileReported])
    }

    // MARK: Editing

    @Test func savingANewNameUpdatesTheProfile() async {
        let rig = await rig(FakeData.me.id)
        rig.model.saveDisplayName("Player Two")
        #expect(rig.model.profileSaving)
        await rig.model.settle()
        #expect(!rig.model.profileSaving)
        #expect(rig.model.takeEvents() == [.profileSaved])
        await until { rig.model.uiState.profile?.user.displayName == "Player Two" }
        #expect(rig.model.uiState.profile?.user.displayName == "Player Two")
    }

    @Test func pickFailuresBecomeTheirMessages() async {
        let rig = await rig(FakeData.me.id)
        rig.model.reportPickFailure(.tooLarge)
        rig.model.reportPickFailure(.unreadable)
        #expect(rig.model.takeEvents() == [.imageTooLarge, .imageUnreadable])
    }

    @Test func eventsAreFailuresOnlyWhenSomethingWentWrong() {
        #expect(ProfileEvent.offline.isFailure)
        #expect(ProfileEvent.bannerNeedsCloud.isFailure)
        #expect(!ProfileEvent.profileSaved.isFailure)
        #expect(!ProfileEvent.requestSent.isFailure)
        #expect(ProfileEvent.allCases.allSatisfy { !$0.message.isEmpty })
    }
}
