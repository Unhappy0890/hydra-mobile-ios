import Foundation
import HydraModel
import HydraNetwork

/// Reads the hosted auth page's final redirect, `hydralauncher://auth?payload=<base64 JSON>`,
/// the same way the desktop's `HydraApi.handleExternalAuth` does. Android's `AuthCallback`.
enum AuthCallback {
    static let prefix = "hydralauncher://auth"

    /// Refresh a little before the server-side expiry, like the desktop.
    private static let expiryMarginMillis: Int64 = 5 * 60 * 1000

    /// `hydralauncher://auth` exactly, optionally followed by a path, query or fragment;
    /// not `hydralauncher://authx`.
    static func matches(_ url: String) -> Bool {
        guard url.hasPrefix(prefix) else { return false }
        guard let next = url.dropFirst(prefix.count).first else { return true }
        return "/?#".contains(next)
    }

    static func expiresAt(nowMillis: Int64, expiresInSeconds: Int64) -> Int64 {
        nowMillis + expiresInSeconds * 1000 - expiryMarginMillis
    }

    static func parse(_ url: String, nowMillis: Int64) -> AuthSession? {
        guard matches(url), let question = url.firstIndex(of: "?") else { return nil }
        let query = url[url.index(after: question)...]
        guard let raw = query.split(separator: "&", omittingEmptySubsequences: false)
            .first(where: { $0.hasPrefix("payload=") })?
            .dropFirst("payload=".count)
        else { return nil }
        // Keep '+' literal: it's a base64 character here, not an encoded space.
        guard let encoded = String(raw).replacingOccurrences(of: "+", with: "%2B").removingPercentEncoding,
              let json = decodeBase64(encoded),
              let payload = try? HydraJSON.decoder().decode(AuthPayloadDTO.self, from: json)
        else { return nil }
        let accessToken = payload.accessToken ?? ""
        let refreshToken = payload.refreshToken ?? ""
        // Without a refresh token the session could never be renewed.
        if accessToken.isBlank || refreshToken.isBlank { return nil }
        return AuthSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            expiresAtMillis: expiresAt(nowMillis: nowMillis, expiresInSeconds: payload.expiresIn ?? 0)
        )
    }

    /// Standard base64, then URL-safe, then lenient (anything outside the alphabet skipped): the
    /// three decoders Android tries. Padding is optional in all of them, as in Java.
    private static func decodeBase64(_ value: String) -> Data? {
        if let data = Data(base64Encoded: padded(value)) { return data }
        if !value.contains("+"), !value.contains("/") {
            let standard = value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            if let data = Data(base64Encoded: padded(standard)) { return data }
        }
        let alphabet = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")
        let filtered = String(value.prefix { $0 != "=" }.filter { alphabet.contains($0) })
        return filtered.isEmpty ? nil : Data(base64Encoded: padded(filtered))
    }

    private static func padded(_ value: String) -> String {
        let remainder = value.count % 4
        return remainder == 0 ? value : value + String(repeating: "=", count: 4 - remainder)
    }
}
