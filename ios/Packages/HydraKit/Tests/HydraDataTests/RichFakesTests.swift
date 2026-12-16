import Foundation
import HydraModel
import Testing

@testable import HydraData

/// First value of a stream, which for state-backed streams is the current state.
private func first<T: Sendable>(_ stream: AsyncStream<T>) async -> T? {
    for await value in stream { return value }
    return nil
}

struct InGameFriendTests {
    @Test func theInGameFriendComesLastAndLeavesTheSeededListAlone() {
        #expect(FakeData.friends.map(\.user.id) == [FakeData.ana.id, FakeData.bruno.id, FakeData.carla.id])
        let last = FakeData.friendsWithInGame.last
        #expect(FakeData.friendsWithInGame.dropLast().map(\.user.id) == FakeData.friends.map(\.user.id))
        #expect(last?.user.id == FakeData.marina.id)
        #expect(last?.presence == .inGame)
        #expect(last?.currentGame?.game.title == FakeData.eldenRing.title)
        #expect(last?.currentGame?.game.coverUrl.isEmpty == false)
    }

    @Test func herProfileSaysTheSame() async throws {
        let profile = FakeProfileRepository()
        var emitted: UserProfile?
        for try await value in profile.profile(userId: FakeData.marina.id) { emitted = value; break }
        #expect(emitted?.presence == .inGame)
        #expect(emitted?.currentGame?.game.id == FakeData.eldenRing.id)
    }
}

struct ProfileRelationTests {
    private func load(_ repository: FakeProfileRepository, _ user: UserSummary) async -> UserProfile? {
        do {
            for try await profile in repository.profile(userId: user.id) { return profile }
        } catch {}
        return nil
    }

    @Test func relationsComeFromTheFriendsRequestsAndBlocks() async {
        let repository = FakeProfileRepository()
        #expect(await load(repository, FakeData.ana)?.relation == .friends)
        #expect(await load(repository, FakeData.marina)?.relation == .friends)
        #expect(await load(repository, FakeData.stranger)?.relation == .requestReceived)
        #expect(await load(repository, FakeData.theo)?.relation == .requestSent)
        #expect(await load(repository, FakeData.lena)?.relation == .unrelated)
        #expect(await load(repository, FakeData.me)?.relation == .myself)
    }

    @Test func aBlockedUserIsNotFound() async {
        #expect(await load(FakeProfileRepository(), FakeData.vera) == nil)
    }

    @Test func profilesYouPassKeepTheirRelation() async {
        let locked = FakeData.profile(for: FakeData.stranger, relation: .unrelated)
        #expect(await load(FakeProfileRepository(profiles: [locked]), FakeData.stranger)?.relation == .unrelated)
    }

    @Test func blockingThroughTheFriendsRepositoryUpdatesTheProfileAndTheBlockedList() async throws {
        let graph = FakeSocialGraph()
        let friends = FakeFriendsRepository(graph: graph)
        let profiles = FakeProfileRepository(graph: graph)
        let settings = FakeSettingsRepository(graph: graph)
        #expect(try await friends.blockUser(userId: FakeData.ana.id))
        #expect(await load(profiles, FakeData.ana) == nil)
        #expect(try await settings.blockedUsers().map(\.user.id).contains(FakeData.ana.id))
        #expect(try await settings.unblock(userId: FakeData.ana.id))
        #expect(await load(profiles, FakeData.ana)?.relation == .unrelated)
    }

    @Test func acceptingARequestMakesThemAFriendOnTheirProfile() async throws {
        let graph = FakeSocialGraph()
        let friends = FakeFriendsRepository(graph: graph)
        let profiles = FakeProfileRepository(graph: graph)
        #expect(try await friends.acceptRequest(requestId: "fr-1"))
        #expect(await load(profiles, FakeData.stranger)?.relation == .friends)
    }

    @Test func lenaHasAnAvatarBadgesAndFriends() async throws {
        let profile = try #require(await load(FakeProfileRepository(), FakeData.lena))
        #expect(profile.user.avatarUrl?.hasPrefix("https://") == true)
        #expect(profile.badges.count == 3)
        #expect(profile.badges.map(\.unlockedAt) == profile.badges.map(\.unlockedAt).sorted(by: >))
        #expect(profile.friends.count == profile.stats.friends)
        let page = try await FakeProfileRepository().friendPage(userId: FakeData.lena.id, skip: 0, take: 5)
        #expect(page.nextSkip == 5)
    }

    @Test func lenaCanBeFoundByFriendCode() async throws {
        let friends = FakeFriendsRepository()
        let code = try #require(FakeData.profile(for: FakeData.lena).friendCode)
        #expect(try await friends.findByFriendCode(code: code)?.id == FakeData.lena.id)
    }
}

struct GameDetailsFollowTheLibraryTests {
    /// The next `count` pages of the game's details.
    private func pages(_ stream: AsyncThrowingStream<GameDetails, any Error>, _ count: Int, until action: (@Sendable () async -> Void)? = nil) async throws -> [GameDetails] {
        var seen: [GameDetails] = []
        for try await details in stream {
            seen.append(details)
            if seen.count == 1, let action { await action() }
            if seen.count == count { break }
        }
        return seen
    }

    @Test func addingAndFavouritingSendNewDetails() async throws {
        let library = FakeLibraryRepository(games: [])
        let catalogue = FakeCatalogueRepository(library: library, session: FakeSessionRepository())
        let game = FakeData.celeste
        let seen = try await pages(catalogue.gameDetails(gameId: game.id), 3) {
            _ = try? await library.addToLibrary(game: game)
            try? await Task.sleep(for: .milliseconds(50))
            _ = try? await library.toggleFavorite(gameId: game.id)
        }
        #expect(seen.map(\.inLibrary) == [false, true, true])
        #expect(seen.map(\.isFavorite) == [false, false, true])
    }

    @Test func signedOutNothingIsInTheLibrary() async throws {
        let catalogue = FakeCatalogueRepository(library: FakeLibraryRepository(), session: FakeSessionRepository(signedIn: false))
        let seen = try await pages(catalogue.gameDetails(gameId: FakeData.witcher.id), 1)
        #expect(seen.first?.inLibrary == false)
        #expect(seen.first?.isFavorite == false)
    }

    @Test func signingOutTakesTheGameOutOfTheLibraryView() async throws {
        let session = FakeSessionRepository()
        let catalogue = FakeCatalogueRepository(library: FakeLibraryRepository(), session: session)
        let seen = try await pages(catalogue.gameDetails(gameId: FakeData.witcher.id), 2) { await session.signOut() }
        #expect(seen.map(\.inLibrary) == [true, false])
        #expect(seen.first?.isFavorite == true)
    }

    @Test func withoutALibraryTheSeededPageIsUnchanged() async throws {
        let seen = try await pages(FakeCatalogueRepository().gameDetails(gameId: FakeData.witcher.id), 1)
        #expect(seen.first == FakeData.details(for: FakeData.witcher))
        #expect(seen.first?.isFavorite == false)
    }
}

struct CatalogueTests {
    @Test func theCatalogueHasMoreThanFiveGamesWithTheSeededOnesFirst() {
        #expect(FakeData.games.count > 5)
        #expect(FakeData.games.prefix(5).map(\.id) == ["steam:292030", "steam:1245620", "steam:1145360", "steam:504230", "launchbox:1001"])
        #expect(Set(FakeData.games.map(\.id)).count == FakeData.games.count)
        #expect(FakeData.games.filter { $0.shop == LibraryGame.classicsShop }.count >= 2)
    }

    @Test func entriesTrackTheLibraryAndSignedOutNothingIsOwned() async throws {
        let library = FakeLibraryRepository(games: [])
        let session = FakeSessionRepository()
        let catalogue = FakeCatalogueRepository(library: library, session: session)
        let added = FakeData.games[1]
        var stages: [[String]] = []
        for try await entries in catalogue.catalogue(category: .hotNow, take: 20) {
            let owned = entries.filter(\.inLibrary).map(\.game.id)
            guard stages.last != owned else { continue }
            stages.append(owned)
            switch stages.count {
            case 1: _ = try await library.addToLibrary(game: added)
            case 2: await session.signOut()
            default: break
            }
            if stages.count == 3 { break }
        }
        #expect(stages == [[], [added.id], []])
    }

    @Test func withoutALibraryNothingIsMarked() async throws {
        for try await entries in FakeCatalogueRepository().catalogue(category: .hotNow, take: 20) {
            #expect(entries.count == FakeData.games.count)
            #expect(entries.allSatisfy { !$0.inLibrary })
        }
    }
}

struct AchievementsAndCompareTests {
    @Test func theDetailsKeepTheSeededPairAndAddHiddenAndSetAchievements() {
        let list = FakeData.details(for: FakeData.witcher).achievements
        #expect(list.prefix(2).map(\.id) == ["a1", "a2"])
        #expect(list.contains { $0.hidden && $0.unlockedAt == nil })
        #expect(list.contains { $0.hidden && $0.unlockedAt != nil })
        #expect(Set(list.compactMap(\.set?.id)).count >= 2)
        #expect(list.contains { $0.unlockedWithoutDate })
        #expect(FakeData.details(for: FakeData.witcher).achievementsTotal == list.count)
    }

    @Test func comparingWithAFriendIsReady() async throws {
        let catalogue = FakeCatalogueRepository()
        guard case let .ready(comparison) = try await catalogue.compareAchievements(gameId: FakeData.witcher.id, userId: FakeData.ana.id) else {
            Issue.record("expected a ready comparison")
            return
        }
        #expect(comparison.target.name == FakeData.ana.displayName)
        #expect(comparison.owner?.name == FakeData.me.displayName)
        #expect(comparison.achievements.count == comparison.target.total)
        #expect(comparison.achievements.contains { $0.mine?.unlocked == true && !$0.theirs.unlocked })
        #expect(comparison.achievements.contains { $0.mine?.unlocked != true && $0.theirs.unlocked })
        #expect(comparison.pointsTotal == comparison.achievements.reduce(0) { $0 + ($1.points ?? 0) })
    }

    @Test func aStrangerStaysHidden() async throws {
        let catalogue = FakeCatalogueRepository()
        #expect(try await catalogue.compareAchievements(gameId: FakeData.witcher.id, userId: FakeData.lena.id) == .profileHidden)
    }

    @Test func friendsAreTheOnesTheFriendsRepositorySays() async throws {
        let friends = FakeFriendsRepository(graph: FakeSocialGraph())
        let catalogue = FakeCatalogueRepository(friends: friends)
        _ = try await friends.undoFriendship(userId: FakeData.ana.id)
        #expect(try await catalogue.compareAchievements(gameId: FakeData.witcher.id, userId: FakeData.ana.id) == .profileHidden)
    }
}

struct ReviewThreadTests {
    @Test func rv1HasTenRepliesThatPageAndTheReviewAgrees() async throws {
        let catalogue = FakeCatalogueRepository(replyPageSize: 4)
        var ids: [String] = []
        var skip = 0
        var pages = 0
        while true {
            let page = try await catalogue.replyPage(gameId: FakeData.witcher.id, reviewId: "rv-1", skip: skip, take: 20)
            ids += page.replies.map(\.id)
            pages += 1
            #expect(page.totalCount == 10)
            guard let next = page.nextSkip else { break }
            skip = next
        }
        #expect(pages == 3)
        #expect(ids.count == 10 && Set(ids).count == 10)
        #expect(ids.first == FakeData.replies[0].id)
        let review = try await catalogue.review(gameId: FakeData.witcher.id, reviewId: "rv-1", recompilationSlug: nil)
        #expect(review.replyCount == 10)
        #expect(FakeData.reviews[0].replyCount == 1)
    }

    @Test func postingAndDeletingMoveTheCount() async throws {
        let catalogue = FakeCatalogueRepository()
        let reply = try #require(try await catalogue.postReply(gameId: FakeData.witcher.id, reviewId: "rv-1", text: "Hi"))
        #expect(catalogue.currentReviewUpdates["rv-1"]?.replyCount == 11)
        #expect(try await catalogue.deleteReply(gameId: FakeData.witcher.id, reviewId: "rv-1", replyId: reply.id))
        #expect(catalogue.currentReviewUpdates["rv-1"]?.replyCount == 10)
    }

    @Test func aReviewWithoutAThreadKeepsItsCount() async throws {
        let catalogue = FakeCatalogueRepository()
        let review = try await catalogue.review(gameId: FakeData.witcher.id, reviewId: "rv-2", recompilationSlug: nil)
        #expect(review.replyCount == 0)
    }
}

struct GiftAndSignOutTests {
    @Test func theInboxHoldsTheGiftFromGift1() async throws {
        let page = try await FakeNotificationsRepository().page(skip: 0, take: 20, unreadOnly: false)
        let gift = try #require(page.notifications.last)
        #expect(gift.isRead == false)
        guard case let .cloudGiftReceived(buyer, months, giftId) = gift.kind else {
            Issue.record("expected a gift notification")
            return
        }
        #expect(giftId == "gift-1" && months == 3 && buyer == FakeData.ana.displayName)
        // The gift it points at is the one the fake cloud serves, waiting to be accepted.
        let served = try await FakeCloudRepository().gift(giftId: "gift-1")
        #expect(served.pendingAcceptance && served.months == months)
        // The seeded three are untouched and in front of it.
        #expect(page.notifications.dropLast().map(\.id) == FakeData.notifications.map(\.id))
        #expect(FakeData.notifications.count == 3)
    }

    @Test func signingOutResetsOnboardingWhenOneIsGiven() async {
        let onboarding = PreferencesOnboardingRepository(store: InMemoryKeyValueStore())
        await onboarding.complete()
        let session = FakeSessionRepository(signedIn: true, onboarding: onboarding)
        #expect(await first(onboarding.completed) == true)
        await session.signOut()
        #expect(await first(onboarding.completed) == false)
        #expect(session.currentSignedIn == false)
    }

    @Test func withoutOnboardingSigningOutOnlySignsOut() async {
        let session = FakeSessionRepository()
        await session.signOut()
        #expect(session.currentSignedIn == false)
    }

    @Test func theFakeDependenciesWireItUp() async {
        let dependencies = HydraDependencies.fake()
        #expect(await first(dependencies.onboarding.completed) == true)
        await dependencies.session.signOut()
        #expect(await first(dependencies.onboarding.completed) == false)
    }
}

struct SeededScreenshotsTests {
    private let game = FakeData.witcher.id

    @Test func theSeededThreeAreStillTheFirstThreeOfTheFeed() {
        #expect(FakeData.screenshotFeed.prefix(3).map(\.id) == FakeData.screenshots.map(\.id))
        #expect(FakeData.screenshots.count == 3)
    }

    @Test func yoursSpanSeveralDays() async throws {
        let mine = try await FakeScreenshotsRepository().userScreenshots(userId: FakeData.me.id, sort: .recent, game: nil, cursor: nil).screenshots
        let days = Set(mine.map { Calendar.current.startOfDay(for: Date(timeIntervalSince1970: Double($0.capturedAt) / 1000)) })
        #expect(days.count >= 3)
    }

    @Test func s1HasFourCommentsAndTheCountAgrees() async throws {
        let repository = FakeScreenshotsRepository()
        let page = try await repository.comments(ownerId: FakeData.me.id, screenshotId: "s-1", sort: .newest, cursor: nil)
        #expect(page.comments.count == 4)
        #expect(page.comments.contains { $0.isHidden } && page.comments.contains { $0.editedAt != nil } && page.comments.contains { $0.authorBannerUrl != nil })
        #expect(try await repository.screenshot(ownerId: FakeData.me.id, screenshotId: "s-1").comments == 4)
        // The seeded value itself is untouched.
        #expect(FakeData.screenshots[0].comments == 0)
    }

    @Test func theCommunityFeedPagesAndItsFirstPageIsAllSpoilers() async throws {
        let repository = FakeScreenshotsRepository(pageSize: 4)
        var cursor: String?
        var pages: [[Screenshot]] = []
        repeat {
            let page = try await repository.gameScreenshots(gameId: game, sort: .recent, cursor: cursor)
            pages.append(page.screenshots)
            cursor = page.nextCursor
        } while cursor != nil
        #expect(pages.count >= 3)
        #expect(pages[0].count == 4 && pages[0].allSatisfy(\.isSpoiler))
        #expect(pages.dropFirst().contains { $0.contains { !$0.isSpoiler } })
        #expect(pages.joined().count == FakeData.screenshotFeed.filter { $0.game.gameId == game }.count)
    }

    @Test func withoutAPageSizeEverythingComesAtOnce() async throws {
        let page = try await FakeScreenshotsRepository().gameScreenshots(gameId: game, sort: .recent, cursor: nil)
        #expect(page.nextCursor == nil)
        #expect(page.screenshots.count == page.total)
    }

    @Test func postingACommentStillCountsOnTopOfTheSeeded() async throws {
        let repository = FakeScreenshotsRepository()
        _ = try await repository.postComment(ownerId: FakeData.me.id, screenshotId: "s-1", bodyHtml: "<p>hi</p>")
        #expect(try await repository.screenshot(ownerId: FakeData.me.id, screenshotId: "s-1").comments == 5)
    }
}

struct FakeFaultsTests {
    @Test func theLaunchArgumentsParseAreasAnyCaseAndAll() {
        let faults = FakeFaults.parse(fail: "Library, hiddenGames,nope", hang: "NOTIFICATIONS")
        #expect(faults.failing == [.library, .hiddenGames])
        #expect(faults.hanging == [.notifications])
        #expect(FakeFaults.parse(fail: "all", hang: nil).failing == Set(FakeFaults.Area.allCases))
        #expect(FakeFaults.parse(fail: nil, hang: "").isEmpty)
    }

    @Test func theNamesInTheDocsAreAreas() {
        for name in ["library", "hiddenGames", "catalogue", "friends", "profile", "cloud", "notifications"] {
            #expect(FakeFaults.Area(rawValue: name) != nil)
        }
    }

    @Test func aFailingAreaThrowsEveryCallAndLeavesTheOthersAlone() async throws {
        let faults = FakeFaults(failing: [.friends])
        let friends = FakeFriendsRepository(faults: faults)
        await #expect(throws: URLError.self) { try await friends.refresh() }
        await #expect(throws: URLError.self) { _ = try await friends.acceptRequest(requestId: "fr-1") }
        #expect(await first(friends.friends()) == nil)
        // Other areas are the plain fakes.
        #expect(try await FakeLibraryRepository(faults: faults).sync())
    }

    @Test func hiddenGamesFailsOnlyTheHiddenGamesCalls() async throws {
        let library = FakeLibraryRepository(faults: FakeFaults(failing: [.hiddenGames]))
        await #expect(throws: URLError.self) { _ = try await library.hiddenGames() }
        #expect(try await library.sync())
        #expect(await first(library.games())?.count == FakeData.libraryGames.count)
        let whole = FakeLibraryRepository(faults: FakeFaults(failing: [.library]))
        await #expect(throws: URLError.self) { _ = try await whole.hiddenGames() }
    }

    @Test func aFailingStreamOfDataThrowsForThrowingStreams() async {
        let catalogue = FakeCatalogueRepository(faults: FakeFaults(failing: [.catalogue]))
        await #expect(throws: URLError.self) { for try await _ in catalogue.gameDetails(gameId: FakeData.witcher.id) {} }
        await #expect(throws: URLError.self) { for try await _ in catalogue.catalogue(category: .hotNow, take: 5) {} }
        let profile = FakeProfileRepository(faults: FakeFaults(failing: [.profile]))
        await #expect(throws: URLError.self) { for try await _ in profile.profile(userId: FakeData.ana.id) {} }
    }

    @Test func aHangingAreaNeverAnswersAndStopsWhenCancelled() async {
        let notifications = FakeNotificationsRepository(faults: FakeFaults(hanging: [.notifications]))
        let call = Task { try await notifications.page(skip: 0, take: 20, unreadOnly: false) }
        let stream = Task { await first(notifications.unreadCount) }
        try? await Task.sleep(for: .milliseconds(100))
        call.cancel()
        stream.cancel()
        let result = await call.result
        #expect({ if case .failure = result { return true } else { return false } }())
        #expect(await stream.value == nil)
    }

    @Test func withoutFaultsNothingChanges() async throws {
        let cloud = FakeCloudRepository(faults: .none)
        #expect(try await cloud.gift(giftId: "gift-1").pendingAcceptance)
        #expect(FakeFaults.launch.isEmpty)
    }
}
