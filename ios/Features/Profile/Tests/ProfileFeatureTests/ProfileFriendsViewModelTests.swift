import Foundation
import Testing
import HydraData
import HydraModel
@testable import ProfileFeature

@MainActor
struct ProfileFriendsViewModelTests {
    private func rig(friends list: [Friend], requests: [FriendRequest] = FakeData.friendRequests) async -> (ProfileFriendsViewModel, ScriptedProfileRepository) {
        let profile = ScriptedProfileRepository(friends: list)
        let model = ProfileFriendsViewModel(
            userId: FakeData.ana.id, displayName: "Ana", total: 3, profile: profile,
            friends: FakeFriendsRepository(requests: requests)
        )
        Task { await model.start() }
        await until { !model.state.loading && model.unaddable != nil }
        return (model, profile)
    }

    @Test func loadsEveryPage() async {
        let list = (0..<120).map(sampleFriend)
        let (model, profile) = await rig(friends: list)
        #expect(model.state.friends.map(\.user.id) == list.map(\.user.id))
        #expect(model.state.total == 120)
        #expect(profile.friendPageCalls.withLock { $0 } == 3)
        #expect(!model.state.failed)
    }

    @Test func theRoutesTotalShowsUntilTheFirstPage() {
        let model = ProfileFriendsViewModel(
            userId: FakeData.ana.id, displayName: "Ana", total: 7, profile: ScriptedProfileRepository(), friends: FakeFriendsRepository()
        )
        #expect(model.state.total == 7)
        #expect(model.state.loading)
        #expect(model.unaddable == nil)
    }

    @Test func youCantAddYourselfYourFriendsOrPendingRequests() async {
        let list = [Friend(user: FakeData.me, presence: .online, currentGame: nil), FakeData.friends[1], Friend(user: FakeData.stranger, presence: .offline, currentGame: nil), sampleFriend(1)]
        let (model, _) = await rig(friends: list)
        await until { model.unaddable?.contains(FakeData.me.id) == true }
        let unaddable = model.unaddable ?? []
        #expect(unaddable.contains(FakeData.me.id))
        #expect(unaddable.contains(FakeData.bruno.id))
        #expect(unaddable.contains(FakeData.stranger.id))
        #expect(!unaddable.contains(sampleFriend(1).user.id))
    }

    @Test func noAddButtonsUntilYourOwnProfileIsKnown() async {
        let profile = ScriptedProfileRepository(friends: [sampleFriend(1)], answersMe: false)
        let model = ProfileFriendsViewModel(
            userId: FakeData.ana.id, displayName: "Ana", total: 1, profile: profile, friends: FakeFriendsRepository(requests: [])
        )
        let running = Task { await model.start() }
        await until { !model.state.loading }
        await model.settle()
        // Your lists have loaded, but not who you are: you could still be on this list.
        #expect(model.unaddable == nil)
        running.cancel()
    }

    @Test func comingBackDoesNotLoadTheListAgain() async {
        let (model, profile) = await rig(friends: (0..<3).map(sampleFriend))
        let again = Task { await model.start() }
        await model.settle()
        #expect(profile.friendPageCalls.withLock { $0 } == 1)
        #expect(model.state.friends.count == 3)
        again.cancel()
    }

    @Test func sendingARequestMakesThemUnaddable() async {
        let eve = Friend(user: FakeData.users[2], presence: .offline, currentGame: nil)
        let (model, _) = await rig(friends: [eve], requests: [])
        let stranger = Friend(user: FakeData.stranger, presence: .offline, currentGame: nil)
        model.sendRequest(stranger)
        #expect(model.unaddable?.contains(FakeData.stranger.id) == true)
        await model.settle()
        #expect(model.takeEvents() == [.requestSent])
        #expect(model.unaddable?.contains(FakeData.stranger.id) == true)
    }

    @Test func aRefusedRequestLetsYouTryAgain() async {
        let (model, _) = await rig(friends: [], requests: [])
        let unknown = sampleFriend(9)
        model.sendRequest(unknown)
        await model.settle()
        #expect(model.takeEvents() == [.requestFailed])
        #expect(model.unaddable?.contains(unknown.user.id) == false)
    }

    @Test func searchMatchesNamesIgnoringCaseAndSpaces() {
        let list = [sampleFriend(1), sampleFriend(12), sampleFriend(3)]
        #expect(list.matching("  player 1 ").map(\.user.id) == ["u-1", "u-12"])
        #expect(list.matching("").count == 3)
        #expect(list.matching("nobody").isEmpty)
    }
}

