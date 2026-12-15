import Foundation
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

@Suite struct FeatureFlagsTests {
    private final class Answer: Sendable {
        let flags = Mutex(StubResponse.json(#"["SCREENSHOTS","RECOMPILATIONS"]"#))
    }

    private let answer = Answer()
    private let store = InMemoryKeyValueStore()
    private let server = StubServer()

    init() {
        server.on("/features") { [answer] _ in answer.flags.withLock { $0 } }
    }

    @Test func flagsLoadAndAreKeptForTheNextLaunch() async throws {
        let flags = FeatureFlags(api: server.api, session: TestSession(signedIn: true), network: TestNetwork(), store: store)
        try await waitUntil { flags.currentEnabled == [FeatureFlags.screenshots, FeatureFlags.recompilations] }
        #expect(flags.currentKnown)

        // Next launch, offline: the last known set shows at once.
        let offline = HydraAPI(client: unreachableClient())
        let next = FeatureFlags(api: offline, session: TestSession(signedIn: true), network: TestNetwork(online: false), store: store)
        #expect(next.currentEnabled == [FeatureFlags.screenshots, FeatureFlags.recompilations])
        #expect(next.currentKnown)
    }

    @Test func signingOutForgetsTheAccountsFlagsUntilTheyReload() async throws {
        let session = TestSession(signedIn: true)
        let flags = FeatureFlags(api: server.api, session: session, network: TestNetwork(), store: store)
        try await waitUntil { flags.currentEnabled.contains(FeatureFlags.screenshots) }

        answer.flags.withLock { $0 = .json(#"["GLOBAL_LEADERBOARDS"]"#) }
        session.state.send(false)

        try await waitUntil { flags.currentEnabled == [FeatureFlags.globalLeaderboards] }
        #expect(flags.currentKnown)
        #expect(store.strings(forKey: "hydra_feature_flags.last_known") == [FeatureFlags.globalLeaderboards])
    }

    @Test func aFailedLoadRetriesWhenBackOnline() async throws {
        answer.flags.withLock { $0 = .json("", status: 500) }
        let network = TestNetwork(online: false)
        let flags = FeatureFlags(api: server.api, session: TestSession(signedIn: false), network: network, store: store)
        try await waitUntil { server.requests(method: "GET", path: "/features").count == 1 }
        #expect(flags.currentEnabled.isEmpty)

        answer.flags.withLock { $0 = .json(#"["SCREENSHOTS"]"#) }
        // Back online, as often as it takes for the watcher (which starts after the failed load) to see it.
        try await waitUntil {
            network.online.send(false)
            network.online.send(true)
            return flags.currentEnabled == [FeatureFlags.screenshots]
        }
    }
}
