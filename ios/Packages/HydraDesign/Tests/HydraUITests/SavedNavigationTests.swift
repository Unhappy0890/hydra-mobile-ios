import Foundation
import Testing
import HydraData
import HydraModel
@testable import HydraUI

@Suite struct SavedNavigationTests {
    private let paths: [AppTab: [AppRoute]] = [
        .home: [.game(gameId: "steam:1"), .achievements(gameId: "steam:1")],
        .ranking: [.leaderboard(period: "week", scope: "friends"), .leaderboardStats],
    ]

    @Test func roundTripsPathsStatesAndOwner() throws {
        let saved = SavedNavigation(
            owner: .user("u-1"),
            paths: paths,
            states: [.home: [1: ["achievements": #"{"filter":"locked"}"#]]]
        )
        let restored = try #require(SavedNavigation.decoded(saved.encoded))
        #expect(restored == saved)
        #expect(SavedNavigation.decoded(SavedNavigation(owner: .guest, paths: paths).encoded)?.owner == .guest)
    }

    @Test func nothingPushedSavesNothing() {
        #expect(SavedNavigation(owner: .guest, paths: [.home: []]).encoded.isEmpty)
        #expect(SavedNavigation.decoded(Data()) == nil)
    }

    @Test func statesOutsideThePathsAreDropped() {
        let saved = SavedNavigation(owner: .guest, paths: [.home: [.search]], states: [
            .home: [0: ["search": "{}"], 1: ["x": "{}"]],
            .library: [0: ["x": "{}"]],
        ])
        #expect(saved.states == [.home: [0: ["search": "{}"]]])
    }

    @Test func anotherVersionOrBrokenJSONIsDropped() {
        #expect(SavedNavigation.decoded(Data(#"{"v":2,"paths":{"home":[{"r":"search"}]}}"#.utf8)) == nil)
        #expect(SavedNavigation.decoded(Data("not json".utf8)) == nil)
        #expect(SavedNavigation.decoded(Data(#"{"v":1,"paths":{"home":{"r":"search"}}}"#.utf8)) == nil)
    }

    /// A route this build can't read goes, with every screen pushed from it; the screens under it
    /// and the other tabs stay.
    @Test func anUnknownRouteDropsItselfAndWhatFollows() throws {
        let data = Data(#"""
        {"v":1,"owner":"u-1",
         "paths":{"home":[{"r":"game","game":"steam:1"},{"r":"future","x":1},{"r":"search"}],
                  "library":[{"r":"hiddenGames"}],
                  "arcade":[{"r":"search"}]},
         "states":{"home":{"0":{"a":"1"},"2":{"b":"2"}}}}
        """#.utf8)
        let saved = try #require(SavedNavigation.decoded(data))
        #expect(saved.paths == [.home: [.game(gameId: "steam:1")], .library: [.hiddenGames]])
        #expect(saved.states == [.home: [0: ["a": "1"]]])
    }

    @Test func aStackWhoseFirstRouteIsUnknownIsDropped() {
        let data = Data(#"{"v":1,"paths":{"home":[{"r":"future"},{"r":"search"}]}}"#.utf8)
        #expect(SavedNavigation.decoded(data) == nil)
    }

    // MARK: Session guards

    @Test func onlyTheOwnerGetsItBack() {
        let saved = SavedNavigation(owner: .user("u-1"), paths: paths)
        #expect(saved.restorable(for: .user("u-1")) == saved)
        #expect(saved.restorable(for: .user("u-2")) == nil, "someone else signed in")
        #expect(saved.restorable(for: .guest) == nil, "signed out since")
        #expect(saved.restorable(for: nil) == nil, "couldn't tell who's signed in")
        #expect(SavedNavigation(owner: .guest, paths: paths).restorable(for: .user("u-1")) == nil, "signed in since")
    }

    /// A guest's stacks stop before the first screen that needs an account.
    @Test func aGuestGetsNoAccountScreens() throws {
        let saved = SavedNavigation(
            owner: .guest,
            paths: [
                .home: [.game(gameId: "steam:1"), .notifications, .search],
                .ranking: [.leaderboardStats],
                .settings: [.settingsSection(.app)],
            ],
            states: [.home: [0: ["a": "1"], 2: ["b": "2"]]]
        )
        let restored = try #require(saved.restorable(for: .guest))
        #expect(restored.paths == [.home: [.game(gameId: "steam:1")], .settings: [.settingsSection(.app)]])
        #expect(restored.states == [.home: [0: ["a": "1"]]])
        #expect(SavedNavigation(owner: .guest, paths: [.friends: [.officialChat]]).restorable(for: .guest) == nil)
    }

    @Test func restoresForTheSameUser() async {
        let session = FakeSessionRepository(signedIn: true)
        let data = SavedNavigation(owner: .user(FakeData.me.id), paths: paths).encoded
        let restored = await SavedNavigation.restoring(data, session: session, push: FakePushRepository(session: session))
        #expect(restored?.paths == paths)
    }

    @Test func dropsForAnotherUser() async {
        let session = FakeSessionRepository(signedIn: true)
        let data = SavedNavigation(owner: .user("someone-else"), paths: paths).encoded
        #expect(await SavedNavigation.restoring(data, session: session, push: FakePushRepository(session: session)) == nil)
    }

    @Test func dropsAfterSigningOut() async {
        let session = FakeSessionRepository(signedIn: false)
        let data = SavedNavigation(owner: .user(FakeData.me.id), paths: paths).encoded
        #expect(await SavedNavigation.restoring(data, session: session, push: FakePushRepository(session: session)) == nil)
    }

    @Test func aGuestSaveRestoresForTheGuestOnly() async {
        let data = SavedNavigation(owner: .guest, paths: [.home: [.search]]).encoded
        let guest = FakeSessionRepository(signedIn: false)
        #expect(await SavedNavigation.restoring(data, session: guest, push: FakePushRepository(session: guest))?.paths == [.home: [.search]])
        let signedIn = FakeSessionRepository(signedIn: true)
        #expect(await SavedNavigation.restoring(data, session: signedIn, push: FakePushRepository(session: signedIn)) == nil)
    }

    /// No saved account and no answer from the API in time: no guess, no restore.
    @Test func dropsWhenTheUserCantBeConfirmedInTime() async {
        let session = FakeSessionRepository(signedIn: true)
        let data = SavedNavigation(owner: .user("u-1"), paths: paths).encoded
        let restored = await SavedNavigation.restoring(data, session: session, push: SlowPush(), timeout: .milliseconds(50))
        #expect(restored == nil)
    }

    @Test func theOwnerIsTheSignedInUserOrTheGuest() async {
        let signedIn = FakeSessionRepository(signedIn: true)
        #expect(await NavigationOwner.current(session: signedIn, push: FakePushRepository(session: signedIn)) == .user(FakeData.me.id))
        let guest = FakeSessionRepository(signedIn: false)
        #expect(await NavigationOwner.current(session: guest, push: FakePushRepository(session: guest)) == .guest)
        #expect(await NavigationOwner.current(session: signedIn, push: SlowPush(), timeout: .milliseconds(50)) == nil)
    }
}

/// A push repository whose account never loads.
private struct SlowPush: PushRepository {
    var availability: AsyncStream<Bool?> { AsyncStream { $0.yield(nil) } }
    var currentAvailability: Bool? { nil }
    func register(token: String) async throws -> Bool { true }
    func signedInUserId() async throws -> String? {
        try await Task.sleep(for: .seconds(60))
        return "u-1"
    }
    func isCurrentUser(userId: String) -> Bool { false }
}

@Suite struct TabNavigationRestoreTests {
    private let start = ContinuousClock.now
    private func at(_ millis: Int) -> ContinuousClock.Instant { start.advanced(by: .milliseconds(millis)) }

    @Test func startsWithTheRestoredStacks() {
        let navigation = TabNavigation(paths: [.home: [.search, .game(gameId: "steam:1")], .library: []])
        #expect(navigation.tab == .home)
        #expect(navigation.path(.home) == [.search, .game(gameId: "steam:1")])
        #expect(navigation.shown == .init(tab: .home, depth: 2, route: .game(gameId: "steam:1")))
        #expect(navigation.savedPaths == [.home: [.search, .game(gameId: "steam:1")]])
    }

    @Test func savedPathsFollowEveryEdit() {
        var navigation = TabNavigation(paths: [.home: [.search]])
        navigation.push(.game(gameId: "steam:1"), on: .home, now: at(0))
        navigation.tapTab(.ranking)
        navigation.push(.leaderboardStats, on: .ranking, now: at(1_000))
        #expect(navigation.savedPaths == [.home: [.search, .game(gameId: "steam:1")], .ranking: [.leaderboardStats]])
        navigation.tapTab(.ranking)
        navigation.setPath([.search], on: .home, now: at(2_000))
        #expect(navigation.savedPaths == [.home: [.search]])
    }

    /// Save, read back, start a new shell from it: the same stacks.
    @Test func aSavedShellComesBackTheSame() throws {
        var navigation = TabNavigation()
        navigation.push(.search, on: .home, now: at(0))
        navigation.push(.game(gameId: "steam:1"), on: .home, now: at(1_000))
        navigation.push(.profile(userId: "u-1"), on: .friends, now: at(2_000))
        let data = SavedNavigation(owner: .user("u-1"), paths: navigation.savedPaths).encoded
        let saved = try #require(SavedNavigation.decoded(data)?.restorable(for: .user("u-1")))
        let restored = TabNavigation(paths: saved.paths)
        #expect(restored.savedPaths == navigation.savedPaths)
    }

    /// A debug launch (`-HydraRoute`) replaces what was restored.
    @Test func aDebugRouteWins() {
        var navigation = TabNavigation(paths: [.home: [.search, .game(gameId: "steam:1")]])
        navigation.reset(tab: .home, route: .notifications)
        #expect(navigation.path(.home) == [.notifications])
    }
}
