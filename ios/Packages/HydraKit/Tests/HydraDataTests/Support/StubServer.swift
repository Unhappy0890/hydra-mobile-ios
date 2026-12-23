import Foundation
import HydraNetwork
import HydraShared
import Synchronization

// The repository test harness: Android's MockWebServer `Dispatcher` + `takeRequest()`, and the
// `TestDoubles.kt` doubles, for Swift Testing.
//
// Usage:
//
//     let server = StubServer()
//     server.on("/catalogue/steam/genres") { request in               // GET, exact path
//         .json(request.query("language") == "pt" ? #"["Ação"]"# : #"["Action"]"#)
//     }
//     server.on("/catalogue/search", method: "POST", json: try fixtureText("search"))
//     server.on(where: { $0.path.hasSuffix("/stats") }, json: "{}")   // any predicate
//     // unmatched requests get 404 {"message":"not-found"}, like Android's dispatcher
//
//     let repository = NetworkCatalogueRepository(api: server.api, steam: server.steam, ...)
//     ... exercise it ...
//     #expect(server.requests(method: "POST", path: "/catalogue/search").first?.json["take"] as? Int == 12)
//
// - `server.client` is an unauthenticated `HTTPClient` on the staging environment; pass a
//   `tokens:` provider to `StubServer(tokens:)` to test signing. `api`, `steam` and `steam250`
//   wrap it. Everything goes through a `StubURLProtocol` session, so nothing touches the network.
// - Routes are matched in registration order; the first match wins, so register specific
//   routes before broad ones. To change an answer mid-test, branch on state in the handler.
// - Paths include the leading slash (`/users/user0001`); `StubRequest.query(_:)` reads query items.
// - `TestSession`, `TestNetwork`, `EmptyLibrary` and `FixedFriends` (bottom of the file) are the
//   Swift `TestDoubles.kt`.

/// A request the code under test sent.
struct StubRequest: Sendable {
    let method: String
    /// With the leading slash, e.g. `/catalogue/search`; the host is not included.
    let path: String
    let host: String?
    let queryItems: [URLQueryItem]
    let body: Data?
    let authorization: String?
    let headers: [String: String]

    func query(_ name: String) -> String? {
        queryItems.first { $0.name == name }?.value
    }

    var bodyText: String { body.map { String(decoding: $0, as: UTF8.self) } ?? "" }

    /// The body as a JSON object; empty when there is none.
    var json: [String: Any] {
        guard let body, let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else { return [:] }
        return object
    }
}

/// What a route answers.
struct StubResponse: Sendable {
    var status: Int
    var body: Data
    var headers: [String: String] = [:]

    static func json(_ text: String, status: Int = 200, headers: [String: String] = [:]) -> StubResponse {
        StubResponse(status: status, body: Data(text.utf8), headers: headers)
    }

    static func data(_ data: Data, status: Int = 200) -> StubResponse {
        StubResponse(status: status, body: data)
    }

    static let notFound = StubResponse.json(#"{"message":"not-found"}"#, status: 404)
    /// A 200 with no body, for endpoints returning `Unit` or a nullable DTO.
    static let empty = StubResponse(status: 200, body: Data())
}

final class StubServer: Sendable {
    typealias Handler = @Sendable (StubRequest) -> StubResponse

    private struct Route: Sendable {
        let matches: @Sendable (StubRequest) -> Bool
        let respond: Handler
    }

    private struct State {
        var routes: [Route] = []
        var requests: [StubRequest] = []
    }

    /// A class so the session's handler can share it (a `Mutex` can't be captured by itself).
    private final class Store: Sendable {
        let state = Mutex(State())
    }

    private let store = Store()
    let client: HTTPClient
    let api: HydraAPI
    let steam: SteamStoreAPI
    let steam250: Steam250API

    init(environment: HydraEnvironment = .staging, tokens: (any AuthTokenProvider)? = nil) {
        let store = store
        let session = StubURLProtocol.sessionWithHeaders { urlRequest in
            let request = StubRequest(urlRequest)
            let route = store.state.withLock { state -> Route? in
                state.requests.append(request)
                return state.routes.first { $0.matches(request) }
            }
            let response = route?.respond(request) ?? .notFound
            return (response.status, response.body, response.headers)
        }
        let client = HTTPClient(environment: environment, session: session, tokens: tokens)
        self.client = client
        api = HydraAPI(client: client)
        steam = SteamStoreAPI(client: client)
        steam250 = Steam250API(client: client)
    }

    // MARK: Routes

    /// Answers `method` + exact `path` through `handler`.
    func on(_ path: String, method: String = "GET", _ handler: @escaping Handler) {
        on(where: { $0.method == method && $0.path == path }, handler)
    }

    func on(_ path: String, method: String = "GET", status: Int = 200, json: String) {
        on(path, method: method) { _ in .json(json, status: status) }
    }

    /// Answers every request `matches` accepts.
    func on(where matches: @escaping @Sendable (StubRequest) -> Bool, _ handler: @escaping Handler) {
        store.state.withLock { $0.routes.append(Route(matches: matches, respond: handler)) }
    }

    func on(where matches: @escaping @Sendable (StubRequest) -> Bool, status: Int = 200, json: String) {
        on(where: matches) { _ in .json(json, status: status) }
    }

    // MARK: Recorded requests

    /// Every request received, in order.
    var requests: [StubRequest] { store.state.withLock { $0.requests } }

    func requests(method: String? = nil, path: String? = nil) -> [StubRequest] {
        requests.filter { (method == nil || $0.method == method) && (path == nil || $0.path == path) }
    }
}

extension StubRequest {
    init(_ request: URLRequest) {
        let url = request.url
        method = request.httpMethod ?? "GET"
        path = url?.path ?? ""
        host = url?.host
        queryItems = url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false)?.queryItems } ?? []
        body = request.httpBody ?? request.httpBodyStream.map(Self.read)
        authorization = request.value(forHTTPHeaderField: "Authorization")
        headers = request.allHTTPHeaderFields ?? [:]
    }

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
