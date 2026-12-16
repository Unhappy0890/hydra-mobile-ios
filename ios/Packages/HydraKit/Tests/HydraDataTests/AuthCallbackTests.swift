import Foundation
import Testing
@testable import HydraData

/// Port of Android's `AuthCallbackTest`.
@Suite struct AuthCallbackTests {
    private let json = #"{"accessToken":"acc+/tok","refreshToken":"ref","expiresIn":3600,"workwondersJwt":"x"}"#

    /// Java's `URLEncoder.encode`: everything but letters, digits and `.-*_` percent-encoded.
    private func urlEncode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789.-*_"))!
    }

    @Test func readsTokensFromAPercentEncodedPayload() throws {
        let payload = urlEncode(base64(json))
        #expect(payload.contains("%"))
        let session = try #require(AuthCallback.parse("hydralauncher://auth?payload=\(payload)", nowMillis: 1_000))
        #expect(session.accessToken == "acc+/tok")
        #expect(session.refreshToken == "ref")
        #expect(session.expiresAtMillis == 1_000 + 3_600_000 - 300_000)
    }

    @Test func keepsAnUnencodedPlusSignAsBase64NotASpace() {
        // Token "tok>>" encodes to base64 that contains '+'.
        let raw = base64(#"{"accessToken":"tok>>","refreshToken":"ref","expiresIn":3600}"#)
        #expect(raw.contains("+"))
        let session = AuthCallback.parse("hydralauncher://auth?lng=en&payload=\(raw)", nowMillis: 0)
        #expect(session?.accessToken == "tok>>")
    }

    @Test func rejectsOtherURLsAndUnreadablePayloads() {
        #expect(!AuthCallback.matches("https://auth.hydralauncher.gg/"))
        #expect(AuthCallback.parse("https://auth.hydralauncher.gg/?payload=abc", nowMillis: 0) == nil)
        #expect(AuthCallback.parse("hydralauncher://auth", nowMillis: 0) == nil)
        #expect(AuthCallback.parse("hydralauncher://auth?payload=%%%", nowMillis: 0) == nil)
        let empty = base64(#"{"refreshToken":"r"}"#)
        #expect(AuthCallback.parse("hydralauncher://auth?payload=\(empty)", nowMillis: 0) == nil)
    }

    @Test func matchesTheAuthCallbackExactly() {
        #expect(AuthCallback.matches("hydralauncher://auth?payload=x"))
        #expect(AuthCallback.matches("hydralauncher://auth/?payload=x"))
        #expect(AuthCallback.matches("hydralauncher://auth"))
        #expect(!AuthCallback.matches("hydralauncher://authx?payload=x"))
        #expect(!AuthCallback.matches("hydralauncher://update-account"))
    }

    @Test func rejectsAPayloadWithoutARefreshTokenWhichCouldNeverBeRenewed() {
        let noRefresh = base64(#"{"accessToken":"a","expiresIn":3600}"#)
        #expect(AuthCallback.parse("hydralauncher://auth?payload=\(noRefresh)", nowMillis: 0) == nil)
    }

    // Beyond Android's tests: the other base64 shapes its decoders accept.

    @Test func readsURLSafeAndUnpaddedBase64() throws {
        let standard = base64(#"{"accessToken":"tok>>?","refreshToken":"ref","expiresIn":60}"#)
        let urlSafe = standard
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        #expect(urlSafe != standard)
        let session = try #require(AuthCallback.parse("hydralauncher://auth?payload=\(urlSafe)", nowMillis: 0))
        #expect(session.accessToken == "tok>>?")
        #expect(session.expiresAtMillis == 60_000 - 300_000)
    }

    @Test func aMissingExpiryCountsAsAlreadyExpired() throws {
        let payload = base64(#"{"accessToken":"a","refreshToken":"r"}"#)
        let session = try #require(AuthCallback.parse("hydralauncher://auth?payload=\(payload)", nowMillis: 1_000_000))
        #expect(session.expiresAtMillis == 1_000_000 - 300_000)
    }
}
