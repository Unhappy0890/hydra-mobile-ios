import Foundation

/// Base64 JSON carried by the auth page's final redirect, `hydralauncher://auth?payload=…`.
/// `expiresIn` is in seconds. The desktop also reads a `workwondersJwt`, which mobile ignores.
/// Missing fields decode as nil; the session code treats them as empty / 0, like Android's defaults.
public struct AuthPayloadDTO: Codable, Sendable {
    public let accessToken: String?
    public let refreshToken: String?
    public let expiresIn: Int64?

    public init(accessToken: String? = nil, refreshToken: String? = nil, expiresIn: Int64? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
    }

    private enum CodingKeys: String, CodingKey { case accessToken, refreshToken, expiresIn }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accessToken = try container.decodeIfPresent(String.self, forKey: .accessToken)
        refreshToken = try container.decodeIfPresent(String.self, forKey: .refreshToken)
        expiresIn = container.decodeLenientSeconds(forKey: .expiresIn)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(accessToken, forKey: .accessToken)
        try container.encodeIfPresent(refreshToken, forKey: .refreshToken)
        try container.encodeIfPresent(expiresIn, forKey: .expiresIn)
    }
}

public struct RefreshTokenRequestDTO: Encodable, Sendable {
    public let refreshToken: String

    public init(refreshToken: String) {
        self.refreshToken = refreshToken
    }
}

/// A new access token for the same session; the refresh token itself doesn't rotate.
public struct RefreshTokenResponseDTO: Codable, Sendable {
    public let accessToken: String?
    public let expiresIn: Int64?

    public init(accessToken: String? = nil, expiresIn: Int64? = nil) {
        self.accessToken = accessToken
        self.expiresIn = expiresIn
    }

    private enum CodingKeys: String, CodingKey { case accessToken, expiresIn }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        accessToken = try container.decodeIfPresent(String.self, forKey: .accessToken)
        expiresIn = container.decodeLenientSeconds(forKey: .expiresIn)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(accessToken, forKey: .accessToken)
        try container.encodeIfPresent(expiresIn, forKey: .expiresIn)
    }
}

private extension KeyedDecodingContainer {
    /// A number of seconds, also as `3600.0` or `"3600"`: Android's lenient `HydraJson` reads those too.
    func decodeLenientSeconds(forKey key: Key) -> Int64? {
        if let value = try? decodeIfPresent(Int64.self, forKey: key) { return value }
        if let value = try? decodeIfPresent(Double.self, forKey: key) { return Int64(exactly: value.rounded(.towardZero)) }
        if let value = try? decodeIfPresent(String.self, forKey: key) { return Int64(value) }
        return nil
    }
}
