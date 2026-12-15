import Foundation

/// Where the app talks to. Builds use staging unless the app target is built with
/// `HYDRA_ENVIRONMENT=production`, the same split as Android's `-Phydra.env=production`.
public struct HydraEnvironment: Sendable, Equatable {
    public let name: String
    /// Hydra API base, with a trailing slash so relative paths resolve under it.
    public let apiURL: URL
    /// Hosted sign-in page.
    public let authURL: URL
    public let steamStoreURL: URL
    public let steam250URL: URL
    /// Steam's public Web API (`IPlayerService/…`), Android's `STEAM_WEB_API_URL`.
    public let steamWebURL: URL

    public init(
        name: String,
        apiURL: URL,
        authURL: URL,
        steamStoreURL: URL,
        steam250URL: URL,
        steamWebURL: URL = URL(string: "https://api.steampowered.com/")!
    ) {
        self.name = name
        self.apiURL = apiURL
        self.authURL = authURL
        self.steamStoreURL = steamStoreURL
        self.steam250URL = steam250URL
        self.steamWebURL = steamWebURL
    }

    public static let staging = HydraEnvironment(
        name: "staging",
        apiURL: URL(string: "https://api-staging.hydralauncher.gg/")!,
        authURL: URL(string: "https://auth-staging.hydralauncher.gg")!,
        steamStoreURL: URL(string: "https://store.steampowered.com/")!,
        steam250URL: URL(string: "https://steam250.com/")!
    )

    public static let production = HydraEnvironment(
        name: "production",
        apiURL: URL(string: "https://hydra-api-us-east-1.losbroxas.org/")!,
        authURL: URL(string: "https://auth.hydralauncher.gg")!,
        steamStoreURL: URL(string: "https://store.steampowered.com/")!,
        steam250URL: URL(string: "https://steam250.com/")!
    )
}
