import Foundation
import Synchronization
import Testing
import HydraShared
@testable import HydraNetwork

private actor FakeTokens: AuthTokenProvider {
    var current: String?
    let refreshed: String?
    private(set) var refreshCount = 0

    init(current: String?, refreshed: String? = nil) {
        self.current = current
        self.refreshed = refreshed
    }

    func accessToken() async -> String? { current }

    func refreshAfterRejection(_ rejected: String) async -> String? {
        refreshCount += 1
        current = refreshed
        return refreshed
    }
}

private struct Echo: Decodable, Equatable { let ok: Bool }

@Suite struct HTTPClientTests {
    @Test func signsApiRequestsWithBearerToken() async throws {
        let session = StubURLProtocol.session { request in
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer abc")
            #expect(request.url?.absoluteString == "https://api-staging.hydralauncher.gg/catalogue/hot?take=12")
            return (200, Data(#"{"ok":true}"#.utf8))
        }
        let client = HTTPClient(environment: .staging, session: session, tokens: FakeTokens(current: "abc"))
        let echo: Echo = try await client.decode(HTTPRequest(.get, "catalogue/hot", query: .query(.q("take", 12), .q("skip", nil as Int?))))
        #expect(echo == Echo(ok: true))
    }

    @Test func refreshesOnceAfter401AndRetries() async throws {
        let session = StubURLProtocol.session { request in
            let auth = request.value(forHTTPHeaderField: "Authorization")
            return auth == "Bearer fresh" ? (200, Data(#"{"ok":true}"#.utf8)) : (401, Data())
        }
        let tokens = FakeTokens(current: "stale", refreshed: "fresh")
        let client = HTTPClient(environment: .staging, session: session, tokens: tokens)
        let echo: Echo = try await client.decode(HTTPRequest(.get, "profile/me"))
        #expect(echo.ok)
        #expect(await tokens.refreshCount == 1)
    }

    @Test func otherHostsAreNeverSigned() async throws {
        let session = StubURLProtocol.session { request in
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            return (200, Data("{}".utf8))
        }
        let client = HTTPClient(environment: .staging, session: session, tokens: FakeTokens(current: "abc"))
        try await client.send(HTTPRequest(.get, "api/appdetails", baseURL: HydraEnvironment.staging.steamStoreURL))
    }

    @Test func mapsHttpFailuresAndNotFound() async throws {
        let session = StubURLProtocol.session { _ in (404, Data(#"{"message":"Game not found"}"#.utf8)) }
        let client = HTTPClient(environment: .staging, session: session)
        await #expect(throws: APIError.self) { try await client.send(HTTPRequest(.get, "games/steam/1/stats")) }
        do {
            try await client.send(HTTPRequest(.get, "games/steam/1/stats"))
        } catch let error as APIError {
            #expect(error.isNotFound)
            #expect(error.serverMessage == "Game not found")
        }
    }

    @Test func mapsConnectivityFailuresToOffline() async throws {
        let session = StubURLProtocol.session { _ in throw URLError(.notConnectedToInternet) }
        let client = HTTPClient(environment: .staging, session: session)
        await #expect(throws: APIError.offline) { try await client.send(HTTPRequest(.get, "features")) }
    }

    @Test func steamWebAchievementsHitSteamUnsigned() async throws {
        let seen = Mutex<URLRequest?>(nil)
        let session = StubURLProtocol.session { request in
            seen.withLock { $0 = request }
            return (200, Data(#"{"response":{}}"#.utf8))
        }
        let client = HTTPClient(environment: .staging, session: session, tokens: FakeTokens(current: "abc"))
        _ = try await SteamWebAPI(client: client).gameAchievements(appId: "570", language: "english")
        let request = try #require(seen.withLock { $0 })
        #expect(request.url?.absoluteString == "https://api.steampowered.com/IPlayerService/GetGameAchievements/v1/?appid=570&language=english")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func exchangeReturnsTheSuccessStatus() async throws {
        let session = StubURLProtocol.session { _ in (202, Data(#"{"status":"pending"}"#.utf8)) }
        let client = HTTPClient(environment: .staging, session: session)
        let result = try await client.exchange(HTTPRequest(.post, "chat/images"))
        #expect(result.status == 202)
        #expect(result.data == Data(#"{"status":"pending"}"#.utf8))
    }

    @Test func httpErrorsCarryTheResponseHeaders() async throws {
        let session = StubURLProtocol.sessionWithHeaders { _ in (429, Data("{}".utf8), ["Retry-After": "120", "X-Other": "1"]) }
        let client = HTTPClient(environment: .staging, session: session)
        let error = try await #require(throws: APIError.self) { try await client.send(HTTPRequest(.get, "games/steam/1/stats")) }
        #expect(error.status == 429)
        #expect(error.header("retry-after") == "120")
        #expect(error.header("X-OTHER") == "1")
        #expect(error.header("Missing") == nil)
        #expect(error.retryAfter == .seconds(120))
    }

    @Test(arguments: [
        ("120", Duration?.some(.seconds(120))),
        (" 7 ", .some(.seconds(7))),
        ("+5", .some(.seconds(5))),
        ("0", .some(.zero)),
        ("-3", .some(.seconds(-3))),
        // Android reads whole seconds only; a date or fraction is no Retry-After.
        ("Wed, 21 Oct 2026 07:28:00 GMT", nil),
        ("1.5", nil),
        ("", nil),
        ("soon", nil),
        ("99999999999999999999", nil),
    ])
    func retryAfterReadsWholeSecondsLikeAndroid(header: String, expected: Duration?) {
        let error = APIError.http(status: 429, body: Data(), headers: ["retry-after": header])
        #expect(error.retryAfter == expected)
    }

    @Test func retryAfterIsNilWithoutTheHeaderOrAnHttpAnswer() {
        #expect(APIError.http(status: 429, body: Data()).retryAfter == nil)
        #expect(APIError.offline.retryAfter == nil)
        #expect(APIError.offline.header("Retry-After") == nil)
    }

    @Test func nullBodyDecodesAsNil() async throws {
        let session = StubURLProtocol.session { _ in (200, Data("null".utf8)) }
        let client = HTTPClient(environment: .staging, session: session)
        let value: Echo? = try await client.decodeIfPresent(HTTPRequest(.get, "catalogue/filters"))
        #expect(value == nil)
    }

    @Test func plusInQueryIsEncoded() async throws {
        let session = StubURLProtocol.session { request in
            #expect(request.url?.query == "query=c%2B%2B")
            return (200, Data("[]".utf8))
        }
        let client = HTTPClient(environment: .staging, session: session)
        try await client.send(HTTPRequest(.get, "catalogue/search/suggestions", query: [URLQueryItem(name: "query", value: "c++")]))
    }
}
