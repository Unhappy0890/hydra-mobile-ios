import Foundation

/// The Hydra API, one async method per Retrofit method of Android's `HydraApi`, same names and
/// parameters. Endpoints live in extensions grouped by domain (`HydraAPI+Catalogue.swift`, …).
public struct HydraAPI: Sendable {
    public let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }
}

extension HydraAPI {
    /// `GET features`: feature flags enabled for this client.
    public func features() async throws -> [String] {
        try await client.decode(HTTPRequest(.get, "features"))
    }
}

/// Steam's store API (`appdetails`), mirroring Android's `SteamStoreApi`.
public struct SteamStoreAPI: Sendable {
    public let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }

    var baseURL: URL { client.environment.steamStoreURL }
}

/// steam250.com HTML lists, mirroring Android's `Steam250Api`.
public struct Steam250API: Sendable {
    public let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }

    var baseURL: URL { client.environment.steam250URL }
}

/// Steam's public Web API, mirroring Android's `SteamWebApi`.
public struct SteamWebAPI: Sendable {
    public let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }

    var baseURL: URL { client.environment.steamWebURL }

    public func gameAchievements(appId: String, language: String) async throws -> SteamGameAchievementsEnvelopeDTO {
        try await client.decode(HTTPRequest(
            .get,
            "IPlayerService/GetGameAchievements/v1/",
            query: .query(.q("appid", appId), .q("language", language)),
            baseURL: baseURL
        ))
    }
}
