import Foundation
import HydraModel

/// Who is your friend, who you asked, who asked you and who you blocked, in one place. The fake
/// friends, profile and settings repositories built over the same graph agree: blocking from a
/// profile lists them under blocked users, accepting a request turns their profile into a friend's.
public final class FakeSocialGraph: Sendable {
    let friends: ValueBroadcast<[Friend]>
    let requests: ValueBroadcast<[FriendRequest]>
    let blocked: ValueBroadcast<[BlockedUser]>

    public init(
        friends: [Friend] = FakeData.friendsWithInGame,
        requests: [FriendRequest] = FakeData.friendRequestsWithSent,
        blocked: [BlockedUser] = FakeData.blockedInGraph
    ) {
        self.friends = ValueBroadcast(friends)
        self.requests = ValueBroadcast(requests)
        self.blocked = ValueBroadcast(blocked)
    }

    /// How `userId` stands to you; nil when you blocked them (the API doesn't show their profile).
    static func relation(of userId: String, friends: [Friend], requests: [FriendRequest], blocked: [BlockedUser]) -> Relation? {
        if blocked.contains(where: { $0.user.id == userId }) { return nil }
        if friends.contains(where: { $0.user.id == userId }) { return .friends }
        if let request = requests.first(where: { $0.user.id == userId }) {
            return request.direction == .sent ? .requestSent : .requestReceived
        }
        return .unrelated
    }
}
