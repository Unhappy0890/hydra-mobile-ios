import Foundation
import HydraModel
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

// Doubles shared by the friends, chat and realtime tests.

/// Android's `METHOD /path → code and body` route table in `NetworkChatRepositoryTest`, on a
/// `StubServer`: `NONCE` in a body becomes the request's `clientNonce`. Unknown routes are 404s.
final class ChatRoutes: Sendable {
    private let routes = SocialLock<[String: (status: Int, body: String)]>([:])
    let server = StubServer()

    init() {
        let routes = routes
        server.on(where: { _ in true }) { request in
            let route = routes.withLock { $0["\(request.method) \(request.path)"] }
            guard let route else { return .notFound }
            let nonce = request.bodyText.firstMatch(of: /"clientNonce":"([^"]+)"/).map { String($0.output.1) } ?? ""
            return .json(route.body.replacingOccurrences(of: "NONCE", with: nonce), status: route.status)
        }
    }

    subscript(_ key: String) -> (status: Int, body: String)? {
        get { routes.withLock { $0[key] } }
        set { routes.withLock { $0[key] = newValue } }
    }

    func sent(_ method: String, _ path: String) -> [StubRequest] {
        server.requests(method: method, path: path)
    }
}

/// A `Mutex` that closures can share.
final class SocialLock<Value: Sendable>: Sendable {
    private let state: Mutex<Value>

    init(_ value: Value) {
        state = Mutex(value)
    }

    func withLock<T>(_ body: (inout Value) -> T) -> T {
        state.withLock { body(&$0) }
    }
}

/// `routes[key] = route(body, code: code)`.
func route(_ body: String, code: Int = 200) -> (status: Int, body: String) { (code, body) }

/// A session for presigned uploads, which carry no Hydra credentials: answers 200 to every PUT
/// and records what was sent.
final class UploadServer: Sendable {
    private let recorded = SocialLock<[StubRequest]>([])
    let session: URLSession

    init() {
        let recorded = recorded
        session = StubURLProtocol.session { request in
            recorded.withLock { $0.append(StubRequest(request)) }
            return (200, Data())
        }
    }

    var requests: [StubRequest] { recorded.withLock { $0 } }
}

/// Prepares an image named by its URI as a small file, or one said to fill a message alone for
/// `big`. Android's `FakeImages`.
final class FakeImages: ChatImagePreparer {
    private let discardedIds = Mutex<[String]>([])
    private let directory = FileManager.default.temporaryDirectory.appending(path: "chat-images-\(UUID().uuidString)", directoryHint: .isDirectory)

    var discarded: [String] { discardedIds.withLock { $0 } }

    func prepare(uri: String) async throws -> ChatDraftImage {
        let bytes: Int64 = uri == "big" ? 16 * 1024 * 1024 : 1_024
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: uri)
        try Data(count: uri == "big" ? 1 : Int(bytes)).write(to: file)
        return ChatDraftImage(id: "\(uri)-\(DispatchTime.now().uptimeNanoseconds)", path: file.path, contentType: "image/jpeg", width: 800, height: 600, bytes: bytes)
    }

    func discard(image: ChatDraftImage) {
        discardedIds.withLock { $0.append(image.id) }
    }

    func clear() {}
}

/// A socket the test drives: `open()`, `receive(_:)`, `closeByServer(_:)`, `fail(status:retryAfter:)`.
final class FakeSocket: RealtimeSocket {
    let request: URLRequest
    let events: AsyncStream<RealtimeSocketEvent>
    private let continuation: AsyncStream<RealtimeSocketEvent>.Continuation
    private let closes = Mutex<[Int]>([])

    init(request: URLRequest) {
        self.request = request
        (events, continuation) = AsyncStream.makeStream(of: RealtimeSocketEvent.self)
    }

    /// The codes the client closed the socket with.
    var closedWith: [Int] { closes.withLock { $0 } }

    var authorization: String? { request.value(forHTTPHeaderField: "Authorization") }

    func close(code: Int) {
        closes.withLock { $0.append(code) }
        continuation.yield(.closed(code: code))
        continuation.finish()
    }

    func open() { continuation.yield(.opened) }

    func receive(_ text: String) { continuation.yield(.message(text)) }

    func closeByServer(_ code: Int = 1000) {
        continuation.yield(.closed(code: code))
        continuation.finish()
    }

    func fail(status: Int? = nil, retryAfter: String? = nil) {
        continuation.yield(.failed(status: status, retryAfter: retryAfter))
        continuation.finish()
    }
}

/// Opens `FakeSocket`s, each handed to `behaviour` as it connects (to open, fail, …).
final class FakeTransport: RealtimeTransport {
    private let opened = Mutex<[FakeSocket]>([])
    private let behaviour: @Sendable (_ attempt: Int, _ socket: FakeSocket) -> Void

    /// By default a socket stays connecting until the test acts on it.
    init(_ behaviour: @escaping @Sendable (_ attempt: Int, _ socket: FakeSocket) -> Void = { _, _ in }) {
        self.behaviour = behaviour
    }

    var sockets: [FakeSocket] { opened.withLock { $0 } }

    func connect(_ request: URLRequest) -> any RealtimeSocket {
        let socket = FakeSocket(request: request)
        let attempt = opened.withLock { sockets in
            sockets.append(socket)
            return sockets.count
        }
        behaviour(attempt, socket)
        return socket
    }
}

/// A fixed `Random` for the backoff's jitter.
struct FixedRandom: RealtimeRandom {
    var long: Int64 = 42
    var double: Double = 0.5
    func nextLong(_ until: Int64) -> Int64 { min(long, until - 1) }
    func nextDouble() -> Double { double }
}

/// The clock and the waits of a `RealtimeConnection`: each wait is recorded and moves the clock
/// on; after `limit` waits it blocks until cancelled.
final class FakeClock: Sendable {
    private let state = Mutex((now: Int64(1_000_000), waits: [Int64]()))
    private let limit: Int

    init(limit: Int = 100) {
        self.limit = limit
    }

    var now: Int64 { state.withLock { $0.now } }
    var waits: [Int64] { state.withLock { $0.waits } }

    func advance(_ millis: Int64) { state.withLock { $0.now += millis } }

    func sleep(_ millis: Int64) async throws {
        let count = state.withLock { state in
            state.waits.append(millis)
            state.now += millis
            return state.waits.count
        }
        if count >= limit { try await Task.sleep(for: .seconds(3_600)) }
        await Task.yield()
    }
}

// `firstValue(of:timeout:where:)` lives in LibraryProfileSettingsSupport.swift.
