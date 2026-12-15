import Foundation

// Leaderboards endpoints of Android's `HydraApi`.

extension HydraAPI {
    public func reportLeaderboardEntry(userId: String, request: LeaderboardReportRequestDTO) async throws {
        try await client.send(HTTPRequest.json(.post, "users/\(userId.pathSegment)/report", body: request))
    }

    public func leaderboards(
        window: String,
        scope: String,
        take: Int,
        neighbors: Int
    ) async throws -> LeaderboardBundleDTO {
        try await client.decode(
            HTTPRequest(.get, "leaderboards",
                query: .query(.q("window", window), .q("scope", scope), .q("take", take), .q("neighbors", neighbors))
            )
        )
    }

    public func gameLeaderboards(
        shop: String,
        objectId: String,
        range: String,
        scope: String,
        take: Int,
        neighbors: Int
    ) async throws -> LeaderboardBundleDTO {
        try await client.decode(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/leaderboards",
                query: .query(.q("range", range), .q("scope", scope), .q("take", take), .q("neighbors", neighbors))
            )
        )
    }

    public func myLeaderboardGames(window: String, scope: String) async throws -> LeaderboardMyGamesDTO {
        try await client.decode(
            HTTPRequest(.get, "leaderboards/me/games",
                query: .query(.q("window", window), .q("scope", scope))
            )
        )
    }

    public func playActivity(weeks: Int) async throws -> PlayActivityDTO {
        try await client.decode(HTTPRequest(.get, "users/me/play-activity", query: .query(.q("weeks", weeks))))
    }

    public func friendStreaks() async throws -> FriendStreaksDTO {
        try await client.decode(HTTPRequest(.get, "users/me/friends/streaks"))
    }
}
