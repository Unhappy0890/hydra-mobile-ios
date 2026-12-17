import Foundation
import HydraModel
import HydraNetwork
import Synchronization
@testable import HydraData

/// Android's `AccountRepositoriesTest` dispatcher: routes keyed `METHOD /path`, or
/// `METHOD /path?shop=x` for one shop; anything else is a 404. Routes can change mid-test.
final class RouteTable: Sendable {
    let server = StubServer()
    private final class Box: Sendable {
        let routes = Mutex<[String: StubServer.Handler]>([:])
    }

    private let box = Box()

    init() {
        let box = box
        server.on(where: { _ in true }) { request in
            let key = "\(request.method) \(request.path)"
            let shop = request.query("shop").map { "?shop=\($0)" } ?? ""
            return box.routes.withLock { $0[key + shop] ?? $0[key] }?(request) ?? .notFound
        }
    }

    /// Answers `key` with `response` from now on; write-only, like Android's `routes[...] = ...`.
    subscript(key: String) -> StubResponse? {
        get { nil }
        set {
            guard let response = newValue else { return }
            on(key) { _ in response }
        }
    }

    /// Answers `key` through `handler`, for responses that depend on the request or take time.
    func on(_ key: String, _ handler: @escaping StubServer.Handler) {
        box.routes.withLock { $0[key] = handler }
    }

    var api: HydraAPI { server.api }
    var client: HTTPClient { server.client }

    func sent(_ method: String, _ path: String) -> [StubRequest] {
        server.requests(method: method, path: path)
    }
}

extension StubResponse {
    static func json(_ text: String, code: Int) -> StubResponse { .json(text, status: code) }
}

/// An API on a device with no connection: every call fails like it does offline.
let unreachableAPI = HydraAPI(client: unreachableClient())

/// Friends and requests the test can change.
final class ControllableFriends: FriendsRepository {
    let friendList = ValueBroadcast<[Friend]>([])
    let requestList = ValueBroadcast<[FriendRequest]>([])

    func friends() -> AsyncStream<[Friend]> { friendList.stream() }
    func requests() -> AsyncStream<[FriendRequest]> { requestList.stream() }
    func refreshRequests() async throws {}
    func refresh() async throws {}
    func acceptRequest(requestId: String) async throws -> Bool { true }
    func refuseRequest(requestId: String) async throws -> Bool { true }
    func cancelRequest(requestId: String) async throws -> Bool { true }
    func findByFriendCode(code: String) async throws -> UserSummary? { nil }
    func sendRequest(userId: String) async throws -> Bool { true }
    func undoFriendship(userId: String) async throws -> Bool { true }
    func blockUser(userId: String) async throws -> Bool { true }
}

/// The first value of a stream that satisfies `predicate`, giving up after `timeout`.
func firstValue<Element: Sendable>(
    of stream: AsyncStream<Element>,
    timeout: Duration = .seconds(5),
    where predicate: @escaping @Sendable (Element) -> Bool = { _ in true }
) async throws -> Element {
    try await withThrowingTaskGroup(of: Element?.self) { group in
        group.addTask { await stream.first(where: predicate) }
        group.addTask {
            try await Task.sleep(for: timeout)
            return nil
        }
        defer { group.cancelAll() }
        guard let result = try await group.next(), let value = result else { throw TimedOut() }
        return value
    }
}
