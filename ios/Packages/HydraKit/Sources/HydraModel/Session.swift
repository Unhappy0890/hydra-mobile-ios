import Foundation

/// Tokens from Hydra's hosted sign-in page (same payload the desktop receives).
/// `expiresAtMillis` already has a safety margin taken off.
public struct AuthSession: Sendable, Hashable {
    public var accessToken: String
    public var refreshToken: String
    public var expiresAtMillis: Int64

    public init(accessToken: String, refreshToken: String, expiresAtMillis: Int64) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAtMillis = expiresAtMillis
    }
}

/// The hosted account pages; the raw value is the page's path on the auth site.
public enum AccountPage: String, Sendable, CaseIterable {
    case email = "/update-email"
    case password = "/update-password"
    case delete = "/delete-account"

    public var path: String { rawValue }
}
