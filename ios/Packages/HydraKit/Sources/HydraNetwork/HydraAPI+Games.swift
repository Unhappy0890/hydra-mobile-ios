import Foundation

// Games endpoints of Android's `HydraApi`.

extension HydraAPI {
    public func stats(shop: String, objectId: String) async throws -> GameStatsDTO {
        try await client.decode(HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/stats"))
    }

    public func howLongToBeat(shop: String, objectId: String) async throws -> [HowLongToBeatDTO]? {
        try await client.decodeIfPresent(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/how-long-to-beat")
        )
    }

    public func protonDb(shop: String, objectId: String) async throws -> ProtonDbDTO? {
        try await client.decodeIfPresent(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/protondb")
        )
    }

    public func achievements(shop: String, objectId: String, language: String) async throws -> [AchievementDTO] {
        try await client.decode(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/achievements",
                query: .query(.q("language", language))
            )
        )
    }

    public func combinedAchievements(
        shop: String,
        objectId: String,
        language: String
    ) async throws -> CombinedAchievementsDTO {
        try await client.decode(
            HTTPRequest(.get, "profile/achievements/combined",
                query: .query(.q("shop", shop), .q("objectId", objectId), .q("language", language))
            )
        )
    }

    public func comparedAchievements(
        userId: String,
        shop: String,
        objectId: String,
        language: String
    ) async throws -> JSONValue {
        try await client.decode(
            HTTPRequest(.get, "users/\(userId.pathSegment)/games/achievements/compare",
                query: .query(.q("shop", shop), .q("objectId", objectId), .q("language", language))
            )
        )
    }

    /// Only your unlocked achievements; `[]` when the game isn't in your library.
    public func unlockedAchievements(
        userId: String,
        shop: String,
        objectId: String,
        language: String
    ) async throws -> [UnlockedAchievementDTO] {
        try await client.decode(
            HTTPRequest(.get, "users/\(userId.pathSegment)/games/achievements",
                query: .query(.q("shop", shop), .q("objectId", objectId), .q("language", language))
            )
        )
    }

    public func gameRecompilations(objectId: String) async throws -> [RecompilationSummaryDTO] {
        try await client.decode(HTTPRequest(.get, "games/launchbox/\(objectId.pathSegment)/recompilations"))
    }

    public func recompilation(objectId: String, slug: String) async throws -> RecompilationDetailsDTO {
        try await client.decode(
            HTTPRequest(.get, "games/launchbox/\(objectId.pathSegment)/recompilations/\(slug.pathSegment)")
        )
    }

    public func recompilationReadme(
        objectId: String,
        slug: String,
        language: String
    ) async throws -> RecompilationReadmeDTO {
        try await client.decode(
            HTTPRequest(.get, "games/launchbox/\(objectId.pathSegment)/recompilations/\(slug.pathSegment)/readme",
                query: .query(.q("language", language))
            )
        )
    }

    public func recompilationReleases(objectId: String, slug: String) async throws -> RecompilationReleasesDTO {
        try await client.decode(
            HTTPRequest(.get, "games/launchbox/\(objectId.pathSegment)/recompilations/\(slug.pathSegment)/releases")
        )
    }

    /// SteamGridDB images; `kind` is grids, heroes, logos or icons. 404 when there are none.
    public func gameArtwork(
        shop: String,
        objectId: String,
        kind: String,
        filters: [String: String]
    ) async throws -> ArtworkListDTO {
        try await client.decode(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/artwork/\(kind.pathSegment)",
                query: filters.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            )
        )
    }
}
