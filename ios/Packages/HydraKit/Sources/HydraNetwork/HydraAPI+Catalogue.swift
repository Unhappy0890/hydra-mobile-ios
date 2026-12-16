import Foundation

// Catalogue endpoints of Android's `HydraApi`.

extension HydraAPI {
    public func featured(language: String) async throws -> [ShopAssetsDTO] {
        try await client.decode(HTTPRequest(.get, "catalogue/featured", query: .query(.q("language", language))))
    }

    /// `category` is `hot`, `weekly` or `achievements`.
    public func catalogue(category: String, take: Int = 12, skip: Int = 0) async throws -> [ShopAssetsDTO] {
        try await client.decode(
            HTTPRequest(.get, "catalogue/\(category.pathSegment)",
                query: .query(.q("take", take), .q("skip", skip))
            )
        )
    }

    public func search(request: CatalogueSearchRequestDTO) async throws -> CatalogueSearchResponseDTO {
        try await client.decode(HTTPRequest.json(.post, "catalogue/search", body: request))
    }

    /// Steam's genres in `language` (en, es, pt, ru or fr). Every language lists them in the same order.
    public func steamGenres(language: String) async throws -> [String] {
        try await client.decode(
            HTTPRequest(.get, "catalogue/steam/genres",
                query: .query(.q("language", language))
            )
        )
    }

    /// Steam's user tags in `language` (en, es, pt, ru or fr), by name; search filters on the ids.
    public func steamTags(language: String) async throws -> [String: Int] {
        try await client.decode(HTTPRequest(.get, "catalogue/steam/tags", query: .query(.q("language", language))))
    }

    /// Every Steam developer the catalogue knows, about 75,000.
    public func steamDevelopers() async throws -> [String] {
        try await client.decode(HTTPRequest(.get, "catalogue/steam/developers"))
    }

    /// Every Steam publisher the catalogue knows, about 60,000.
    public func steamPublishers() async throws -> [String] {
        try await client.decode(HTTPRequest(.get, "catalogue/steam/publishers"))
    }

    /// Filter lists for `shop`'s catalogue; the desktop asks for `launchbox` (classics).
    public func catalogueFilters(shop: String) async throws -> CatalogueFiltersDTO? {
        try await client.decodeIfPresent(HTTPRequest(.get, "catalogue/filters", query: .query(.q("shop", shop))))
    }

    public func suggestions(
        query: String,
        limit: Int = 3,
        shop: String = "steam"
    ) async throws -> [SearchSuggestionDTO] {
        try await client.decode(
            HTTPRequest(.get, "catalogue/search/suggestions",
                query: .query(.q("query", query), .q("limit", limit), .q("shop", shop))
            )
        )
    }

    public func similar(shop: String, objectId: String, take: Int = 9) async throws -> [ShopAssetsDTO] {
        try await client.decode(
            HTTPRequest(.get, "catalogue/\(shop.pathSegment)/\(objectId.pathSegment)/similar",
                query: .query(.q("take", take))
            )
        )
    }

    public func assets(shop: String, objectId: String) async throws -> ShopAssetsDTO? {
        try await client.decodeIfPresent(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/assets")
        )
    }

    /// Store text and screenshots for a classic (`launchbox`); Steam games read Steam's app details
    /// instead. `language` is a locale tag like `pt-BR`; untranslated text falls back to English.
    /// The body is `null` for an unknown game.
    public func shopDetails(shop: String, objectId: String, language: String) async throws -> ShopDetailsDTO? {
        try await client.decodeIfPresent(
            HTTPRequest(.get, "games/\(shop.pathSegment)/\(objectId.pathSegment)/shop-details",
                query: .query(.q("language", language))
            )
        )
    }

    /// The same route for an Epic game, which answers in Epic's own shape; `null` when Hydra has no page for it.
    public func epicShopDetails(objectId: String, language: String) async throws -> EpicShopDetailsDTO? {
        try await client.decodeIfPresent(
            HTTPRequest(.get, "games/epic/\(objectId.pathSegment)/shop-details",
                query: .query(.q("language", language))
            )
        )
    }

    public func shopDetailsBatch(request: ShopDetailsBatchRequestDTO) async throws -> [ShopDetailsBatchItemDTO] {
        try await client.decode(HTTPRequest.json(.post, "games/shop-details", body: request))
    }
}
