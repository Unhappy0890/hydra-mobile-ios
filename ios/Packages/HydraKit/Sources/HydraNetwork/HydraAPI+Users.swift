import Foundation

// Users endpoints of Android's `HydraApi`.

extension HydraAPI {
    /// The badge catalogue; `locale` falls back to English server-side.
    public func badges(locale: String) async throws -> [BadgeDTO] {
        try await client.decode(HTTPRequest(.get, "badges", query: .query(.q("locale", locale))))
    }

    public func user(userId: String, shops: [String] = HydraAPI.defaultShops) async throws -> UserProfileDTO {
        try await client.decode(
            HTTPRequest(.get, "users/\(userId.pathSegment)",
                query: shops.map { URLQueryItem(name: "shop", value: $0) }
            )
        )
    }

    public func userStats(userId: String, shops: [String] = HydraAPI.defaultShops) async throws -> UserStatsDTO {
        try await client.decode(
            HTTPRequest(.get, "users/\(userId.pathSegment)/stats",
                query: shops.map { URLQueryItem(name: "shop", value: $0) }
            )
        )
    }

    /// `sortBy`: playedRecently, playtime, achievementCount. Pinned games come back with every
    /// page. The API already merges the Steam and Epic copies of one game into a single entry.
    public func userLibrary(
        userId: String,
        take: Int = 12,
        skip: Int = 0,
        sortBy: String = "playedRecently",
        shops: [String] = HydraAPI.defaultShops
    ) async throws -> UserLibraryDTO {
        try await client.decode(
            HTTPRequest(.get, "users/\(userId.pathSegment)/library",
                query: .query(.q("take", take), .q("skip", skip), .q("sortBy", sortBy)) + shops.map { URLQueryItem(name: "shop", value: $0) }
            )
        )
    }

    public func userReviews(userId: String) async throws -> UserReviewsResponseDTO {
        try await client.decode(HTTPRequest(.get, "users/\(userId.pathSegment)/reviews"))
    }

    public func userFriends(userId: String, take: Int = 20, skip: Int = 0) async throws -> UserFriendsDTO {
        try await client.decode(
            HTTPRequest(.get, "users/\(userId.pathSegment)/friends",
                query: .query(.q("take", take), .q("skip", skip))
            )
        )
    }

    /// `sortBy`: recent, oldest, rare. Returns an empty body when the caller can't see them; decode with `HydraJSON`.
    public func userSouvenirs(
        userId: String,
        take: Int = 24,
        skip: Int = 0,
        sortBy: String = "recent",
        shops: [String] = HydraAPI.defaultShops,
        language: String? = nil
    ) async throws -> Data {
        try await client.send(
            HTTPRequest(.get, "users/\(userId.pathSegment)/souvenirs",
                query: .query(.q("take", take), .q("skip", skip), .q("sortBy", sortBy)) + shops.map { URLQueryItem(name: "shop", value: $0) } + .query(.q("language", language))
            )
        )
    }

    public func blockUser(userId: String) async throws {
        try await client.send(HTTPRequest(.post, "users/\(userId.pathSegment)/block"))
    }

    public func unblockUser(userId: String) async throws {
        try await client.send(HTTPRequest(.post, "users/\(userId.pathSegment)/unblock"))
    }

    public func blocks(take: Int, skip: Int) async throws -> BlocksPageDTO {
        try await client.decode(
            HTTPRequest(.get, "profile/blocks",
                query: .query(.q("take", take), .q("skip", skip))
            )
        )
    }

    public func reportUser(userId: String, request: ReportRequestDTO) async throws {
        try await client.send(HTTPRequest.json(.post, "users/\(userId.pathSegment)/report", body: request))
    }

    /// Likes `souvenirId`, or takes the like back when it's already yours.
    public func likeSouvenir(userId: String, souvenirId: String) async throws {
        try await client.send(
            HTTPRequest(.post, "users/\(userId.pathSegment)/souvenirs/\(souvenirId.pathSegment)/like")
        )
    }

    public func reportSouvenir(userId: String, souvenirId: String, request: ReportRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.post, "users/\(userId.pathSegment)/souvenirs/\(souvenirId.pathSegment)/report", body: request)
        )
    }
}
