import Foundation

// Friends endpoints of Android's `HydraApi`.

extension HydraAPI {
    public func myFriends(take: Int = 100, skip: Int = 0) async throws -> UserFriendsDTO {
        try await client.decode(
            HTTPRequest(.get, "profile/friends",
                query: .query(.q("take", take), .q("skip", skip))
            )
        )
    }

    public func friendRequests() async throws -> [FriendRequestDTO] {
        try await client.decode(HTTPRequest(.get, "profile/friend-requests"))
    }

    public func sendFriendRequest(request: SendFriendRequestDTO) async throws {
        try await client.send(HTTPRequest.json(.post, "profile/friend-requests", body: request))
    }

    /// `userId` is the other user's id; only for requests you received.
    public func answerFriendRequest(userId: String, request: AnswerFriendRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.patch, "profile/friend-requests/\(userId.pathSegment)", body: request)
        )
    }

    /// Cancels a request you sent, or ends a friendship, with `userId`.
    public func deleteFriendship(userId: String) async throws {
        try await client.send(HTTPRequest(.delete, "profile/friend-requests/\(userId.pathSegment)"))
    }
}
