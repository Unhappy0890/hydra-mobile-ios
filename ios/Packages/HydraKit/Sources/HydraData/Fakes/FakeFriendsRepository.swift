import Foundation
import HydraModel

/// In-memory `FriendsRepository`: accepting a request makes the sender a friend, undoing a
/// friendship or blocking removes them.
public final class FakeFriendsRepository: FriendsRepository {
    private let friendList: ValueBroadcast<[Friend]>
    private let requestList: ValueBroadcast<[FriendRequest]>
    private let directory: [UserSummary]

    /// `directory` is who `findByFriendCode` can find, by the code `FakeData.profile(for:)` gives them.
    public init(
        friends: [Friend] = FakeData.friends,
        requests: [FriendRequest] = FakeData.friendRequests,
        directory: [UserSummary] = FakeData.users
    ) {
        friendList = ValueBroadcast(friends)
        requestList = ValueBroadcast(requests)
        self.directory = directory
    }

    public func friends() -> AsyncStream<[Friend]> { friendList.stream() }
    public func requests() -> AsyncStream<[FriendRequest]> { requestList.stream() }
    public func refreshRequests() async throws {}
    public func refresh() async throws {}

    public func acceptRequest(requestId: String) async throws -> Bool {
        // The live API keys a request by the other user's id; the fake data's own ids work too.
        guard let request = requestList.value.first(where: { Self.matches($0, requestId) && $0.direction == .received }) else { return false }
        requestList.update { $0.removeAll { Self.matches($0, requestId) } }
        friendList.update { $0.append(Friend(user: request.user, presence: .offline, currentGame: nil)) }
        return true
    }

    public func refuseRequest(requestId: String) async throws -> Bool { removeRequest(requestId) }
    public func cancelRequest(requestId: String) async throws -> Bool { removeRequest(requestId) }

    public func findByFriendCode(code: String) async throws -> UserSummary? {
        directory.first { FakeData.profile(for: $0).friendCode?.caseInsensitiveCompare(code) == .orderedSame }
    }

    public func sendRequest(userId: String) async throws -> Bool {
        guard let user = directory.first(where: { $0.id == userId }) else { return false }
        requestList.update {
            $0.append(FriendRequest(id: "fr-\(UUID().uuidString.prefix(8))", user: user, direction: .sent, createdAt: FakeData.now))
        }
        return true
    }

    public func undoFriendship(userId: String) async throws -> Bool { removeFriend(userId) }
    public func blockUser(userId: String) async throws -> Bool { removeFriend(userId) }

    private func removeRequest(_ id: String) -> Bool {
        guard requestList.value.contains(where: { Self.matches($0, id) }) else { return false }
        requestList.update { $0.removeAll { Self.matches($0, id) } }
        return true
    }

    private static func matches(_ request: FriendRequest, _ id: String) -> Bool {
        request.id == id || request.user.id == id
    }

    private func removeFriend(_ userId: String) -> Bool {
        guard friendList.value.contains(where: { $0.user.id == userId }) else { return false }
        friendList.update { $0.removeAll { $0.user.id == userId } }
        return true
    }
}
