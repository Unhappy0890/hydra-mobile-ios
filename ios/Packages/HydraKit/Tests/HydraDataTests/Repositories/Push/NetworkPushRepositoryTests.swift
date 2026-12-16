import Foundation
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

/// Android has no test for `NetworkPushRepository`; these cover what it promises: availability
/// from the session and the `PUSH_NOTIFICATIONS` flag, the registration body, and who pushes are for.
@Suite struct NetworkPushRepositoryTests {
    private static let me = #"{"id":"Me000001","displayName":"Night Owl"}"#
    private static let token = "a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90"

    private final class Answer: Sendable {
        let flags = Mutex(StubResponse.json(#"["PUSH_NOTIFICATIONS"]"#))
        let register = Mutex(StubResponse.empty)
    }

    private let answer = Answer()
    private let server = StubServer()
    private let store = InMemoryKeyValueStore()
    private let offline = testOfflineStore()

    init() {
        server.on("/features") { [answer] _ in answer.flags.withLock { $0 } }
        server.on("/profile/me", json: Self.me)
        server.on("/profile/push-token", method: "PUT") { [answer] _ in answer.register.withLock { $0 } }
    }

    private func repository(
        session: TestSession,
        environment: NetworkPushRepository.APNsEnvironment = .development,
        locale: Locale = Locale(identifier: "pt-BR")
    ) -> (push: NetworkPushRepository, account: AccountRepository) {
        let network = TestNetwork()
        let account = AccountRepository(api: server.api, session: session, offline: offline.store, network: network)
        let flags = FeatureFlags(api: server.api, session: session, network: network, store: store)
        let push = NetworkPushRepository(
            api: server.api,
            session: session,
            account: account,
            featureFlags: flags,
            store: store,
            environment: environment,
            locale: { locale }
        )
        return (push, account)
    }

    // MARK: Availability

    @Test func signedInWithTheFlagPushIsAvailable() async throws {
        let (push, _) = repository(session: TestSession(signedIn: true))
        try await waitUntil { push.currentAvailability == true }
    }

    @Test func withoutTheFlagPushIsNotAvailable() async throws {
        answer.flags.withLock { $0 = .json(#"["SCREENSHOTS"]"#) }
        let (push, _) = repository(session: TestSession(signedIn: true))
        try await waitUntil { server.requests(path: "/features").count == 1 }
        try await waitUntil { push.currentAvailability == false }
    }

    @Test func signedOutPushIsNotAvailable() async throws {
        let session = TestSession(signedIn: true)
        let (push, _) = repository(session: session)
        try await waitUntil { push.currentAvailability == true }

        session.state.send(false)
        try await waitUntil { push.currentAvailability == false }
    }

    @Test func availabilityFollowsAndroidsRules() {
        let all: Set<String> = [FeatureFlags.pushNotifications]
        // Until every input has a value, like Kotlin's `combine`.
        #expect(NetworkPushRepository.availability(restored: true, signedIn: true, known: true, enabled: nil) == nil)
        // The stored session isn't read yet.
        #expect(NetworkPushRepository.availability(restored: false, signedIn: false, known: true, enabled: all) == nil)
        #expect(NetworkPushRepository.availability(restored: true, signedIn: false, known: false, enabled: all) == false)
        // A new account's flags are still loading.
        #expect(NetworkPushRepository.availability(restored: true, signedIn: true, known: false, enabled: all) == nil)
        #expect(NetworkPushRepository.availability(restored: true, signedIn: true, known: true, enabled: all) == true)
        #expect(NetworkPushRepository.availability(restored: true, signedIn: true, known: true, enabled: []) == false)
    }

    // MARK: Registration

    @Test func registeringSendsTheTokenWithThisInstallsID() async throws {
        let (push, _) = repository(session: TestSession(signedIn: true))
        #expect(try await push.register(installationId: Self.token))

        let body = try #require(server.requests(method: "PUT", path: "/profile/push-token").first?.json)
        #expect(body["platform"] as? String == "ios")
        #expect(body["language"] as? String == "pt")
        #expect(body["token"] as? String == Self.token)
        #expect(body["apnsEnvironment"] as? String == "development")
        let installationId = try #require(body["installationId"] as? String)
        #expect(UUID(uuidString: installationId) != nil)
        #expect(store.string(forKey: NetworkPushRepository.keyInstallationID) == installationId)
    }

    @Test func theInstallationIDStaysTheSameAcrossLaunchesAndTokens() async throws {
        let (first, _) = repository(session: TestSession(signedIn: true))
        #expect(try await first.register(installationId: Self.token))
        // Next launch, with a new token and a production build.
        let (next, _) = repository(session: TestSession(signedIn: true), environment: .production)
        #expect(try await next.register(installationId: "ffee"))

        let bodies = server.requests(method: "PUT", path: "/profile/push-token").map(\.json)
        #expect(bodies.count == 2)
        #expect(bodies[0]["installationId"] as? String == bodies[1]["installationId"] as? String)
        #expect(bodies[1]["token"] as? String == "ffee")
        #expect(bodies[1]["apnsEnvironment"] as? String == "production")
    }

    @Test func aRefusedRegistrationReportsFailure() async throws {
        answer.register.withLock { $0 = .json(#"{"message":"nope"}"#, status: 500) }
        let (push, _) = repository(session: TestSession(signedIn: true))
        #expect(try await push.register(installationId: Self.token) == false)
    }

    @Test func registeringOfflineReportsFailure() async throws {
        let session = TestSession(signedIn: true)
        let network = TestNetwork(online: false)
        let api = HydraAPI(client: unreachableClient())
        let account = AccountRepository(api: api, session: session, offline: offline.store, network: network)
        let flags = FeatureFlags(api: api, session: session, network: network, store: store)
        let push = NetworkPushRepository(
            api: api, session: session, account: account, featureFlags: flags, store: store, environment: .production
        )
        #expect(try await push.register(installationId: Self.token) == false)
    }

    @Test func theLanguageIsTheBareCode() {
        #expect(NetworkPushRepository.language(Locale(identifier: "pt-BR")) == "pt")
        #expect(NetworkPushRepository.language(Locale(identifier: "zh-Hans-CN")) == "zh")
        #expect(NetworkPushRepository.language(Locale(identifier: "en")) == "en")
    }

    // MARK: Recipient

    @Test func signedInPushesAreForTheAccount() async throws {
        let (push, account) = repository(session: TestSession(signedIn: true))
        #expect(try await push.signedInUserId() == "Me000001")
        try await waitUntil { account.currentMe != nil }
        #expect(push.isCurrentUser(userId: "Me000001"))
        #expect(!push.isCurrentUser(userId: "Someone2"))
    }

    @Test func signedOutPushesAreForNobody() async throws {
        let (push, _) = repository(session: TestSession(signedIn: false))
        #expect(try await push.signedInUserId() == nil)
        #expect(!push.isCurrentUser(userId: "Me000001"))
    }

    @Test func withNoAccountLoadedTheRecipientComesFromTheAPI() async throws {
        // Offline, nothing saved: the wait for a saved account runs out and the API answers nothing.
        let session = TestSession(signedIn: true)
        let network = TestNetwork(online: false)
        let api = HydraAPI(client: unreachableClient())
        let account = AccountRepository(api: api, session: session, offline: offline.store, network: network)
        let flags = FeatureFlags(api: api, session: session, network: network, store: store)
        let push = NetworkPushRepository(
            api: api, session: session, account: account, featureFlags: flags, store: store, environment: .production
        )
        let started = ContinuousClock.now
        #expect(try await push.signedInUserId() == nil)
        #expect(ContinuousClock.now - started >= NetworkPushRepository.savedAccountWait)
    }
}
