import HydraData
import HydraModel
import Synchronization
import Testing

@Suite struct FriendDeparturesTests {
    private let names = ["nova", "pixel", "comet"]

    private func departures(after lists: [[String]]) async -> [Set<String>] {
        let forgotten = Mutex<[Set<String>]>([])
        await ScriptedFriends(lists: lists.map { $0.map(friend) }) {
            forgotten.withLock { $0.append([]) }
        }.followDepartures { id in
            forgotten.withLock { _ = $0[$0.count - 1].insert(id) }
        }
        return forgotten.withLock { $0 }
    }

    private func friend(_ id: String) -> Friend {
        Friend(user: UserSummary(id: id, displayName: id, avatarUrl: nil, isCloudSubscriber: false), presence: .offline, currentGame: nil)
    }

    @Test func aFriendWhoLeavesIsForgotten() async {
        #expect(await departures(after: [names, ["nova", "comet"]]) == [[], ["pixel"]])
    }

    @Test func everyoneIsForgottenWhenTheSessionEnds() async {
        #expect(await departures(after: [names, []]) == [[], Set(names)])
    }

    @Test func aFirstListAndNewFriendsForgetNobody() async {
        #expect(await departures(after: [[], ["nova"], names]) == [[], [], []])
    }

    @Test func aFriendWhoComesBackCanLeaveAgain() async {
        #expect(await departures(after: [["nova"], [], ["nova"], []]) == [[], ["nova"], [], ["nova"]])
    }

    @Test func theSameFriendsWithNewPresenceForgetNobody() async {
        #expect(await departures(after: [names, names.reversed()]) == [[], []])
    }
}

private struct ScriptedFriends: FriendsRepository {
    let lists: [[Friend]]
    let onList: @Sendable () -> Void

    func friends() -> AsyncStream<[Friend]> {
        let remaining = Mutex(lists[...])
        return AsyncStream { [onList] in
            guard let next = remaining.withLock({ $0.popFirst() }) else { return nil }
            onList()
            return next
        }
    }

    func requests() -> AsyncStream<[FriendRequest]> { AsyncStream { nil } }
    func refreshRequests() async throws {}
    func refresh() async throws {}
    func acceptRequest(requestId: String) async throws -> Bool { false }
    func refuseRequest(requestId: String) async throws -> Bool { false }
    func cancelRequest(requestId: String) async throws -> Bool { false }
    func findByFriendCode(code: String) async throws -> UserSummary? { nil }
    func sendRequest(userId: String) async throws -> Bool { false }
    func undoFriendship(userId: String) async throws -> Bool { false }
    func blockUser(userId: String) async throws -> Bool { false }
}
