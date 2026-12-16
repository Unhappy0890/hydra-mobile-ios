import Foundation
import HydraNetwork
import Synchronization
@testable import HydraData

/// A stub API with the shared pieces the media repositories lean on: the feature flags
/// (`/features`) and the signed-in account (`/profile/me`).
final class MediaFixture: Sendable {
    static let meJSON = #"""
    {"id":"Me000001","displayName":"Night Owl","profileImageUrl":"https://cdn/me.png",
     "backgroundImageUrl":"https://cdn/me-bg.png",
     "subscription":{"expiresAt":"2999-01-01T23:59:59.999Z","plan":{"type":"Cloud"}}}
    """#

    let server = StubServer()
    let session: TestSession
    let network = TestNetwork()
    let flags: FeatureFlags
    let account: AccountRepository
    private let offline = testOfflineStore()

    init(signedIn: Bool = true, features: [String] = [], me: String = MediaFixture.meJSON) {
        let encoded = "[" + features.map { "\"\($0)\"" }.joined(separator: ",") + "]"
        server.on("/features", json: encoded)
        server.on("/profile/me", json: me)
        session = TestSession(signedIn: signedIn)
        flags = FeatureFlags(api: server.api, session: session, network: network, store: InMemoryKeyValueStore())
        account = AccountRepository(api: server.api, session: session, offline: offline.store, network: network)
    }

    /// Waits for the feature flags and the account to load.
    func settled(me: Bool = true) async throws {
        try await waitUntil { !self.server.requests(method: "GET", path: "/features").isEmpty && self.flags.currentKnown }
        try await Task.sleep(for: .milliseconds(50))
        if me { _ = try await eventually { self.account.currentMe } }
    }
}

/// Collects what a stream yields until the test looks.
final class Collected<Element: Sendable>: Sendable {
    private final class Store: Sendable {
        let items = Mutex<[Element]>([])
    }

    private let store = Store()
    private let task: Task<Void, Never>

    init(_ stream: AsyncStream<Element>) {
        let store = store
        task = Task {
            for await item in stream { store.items.withLock { $0.append(item) } }
        }
    }

    deinit {
        task.cancel()
    }

    var values: [Element] { store.items.withLock { $0 } }
}
