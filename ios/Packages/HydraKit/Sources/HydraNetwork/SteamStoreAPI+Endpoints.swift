import Foundation

extension SteamStoreAPI {
    /// Keyed by app id; `language` uses Steam names ("english", "brazilian", "schinese"…).
    public func appDetails(
        appId: String,
        language: String,
        countryCode: String = "us"
    ) async throws -> [String: SteamAppDetailsEnvelopeDTO] {
        try await client.decode(HTTPRequest(
            .get,
            "api/appdetails",
            query: .query(.q("appids", appId), .q("l", language), .q("cc", countryCode)),
            baseURL: baseURL
        ))
    }
}
