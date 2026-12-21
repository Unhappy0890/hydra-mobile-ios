import Foundation
import HydraNetwork
import Testing
@testable import HydraData

/// The account parts of Android's `AccountRepositoriesTest`, plus the profile language sync.
@Suite struct AccountRepositoryTests {
    private static let me = #"""
    {"id":"Me000001","displayName":"Night Owl","profileVisibility":"FRIENDS",
     "subscription":{"expiresAt":"2999-01-01T23:59:59.999Z","plan":{"type":"Cloud"}}}
    """#

    private let offline = testOfflineStore()

    /// The account API: `/profile/me` answers `me`, `PATCH /profile` accepts anything.
    private static func server(me: String = AccountRepositoryTests.me) -> StubServer {
        let server = StubServer()
        server.on("/profile/me", json: me)
        server.on("/profile", method: "PATCH", json: "{}")
        return server
    }

    /// The account API on a device with no connection.
    private static let unreachable = HydraAPI(client: unreachableClient())

    private func brazilian() -> Locale { Locale(identifier: "pt-BR") }

    @Test func offlineTheAccountShowsTheLastCopy() async throws {
        let server = Self.server()
        let online = AccountRepository(api: server.api, session: TestSession(signedIn: true), offline: offline.store, network: TestNetwork())
        _ = try await eventually { online.currentMe }

        // The app opens again with no connection.
        let account = AccountRepository(
            api: Self.unreachable,
            session: TestSession(signedIn: true),
            offline: offline.store,
            network: TestNetwork(online: false)
        )

        let me = try await eventually { account.currentMe }
        #expect(me.displayName == "Night Owl")
        #expect(me.subscription?.plan?.type == "Cloud")
    }

    @Test func signedOutThereIsNoAccount() async throws {
        let server = Self.server()
        let account = AccountRepository(api: server.api, session: TestSession(signedIn: false), offline: offline.store, network: TestNetwork())
        #expect(try await account.current() == nil)
        #expect(server.requests(method: "GET", path: "/profile/me").isEmpty)
    }

    @Test func signingOutForgetsTheLoadedAccount() async throws {
        let server = Self.server()
        let session = TestSession(signedIn: true)
        let account = AccountRepository(api: server.api, session: session, offline: offline.store, network: TestNetwork())
        _ = try await eventually { account.currentMe }

        session.state.send(false)

        try await waitUntil { account.currentMe == nil }
    }

    @Test func onlyAFreshAnswerConfirmsTheMembership() async throws {
        let online = AccountRepository(api: Self.server().api, session: TestSession(signedIn: true), offline: offline.store, network: TestNetwork())
        #expect(try await firstValue(of: online.confirmedMembership) { $0 != nil } == true)

        let saved = AccountRepository(api: Self.unreachable, session: TestSession(signedIn: true), offline: offline.store, network: TestNetwork(online: false))
        _ = try await eventually { saved.currentMe }
        #expect(try await firstValue(of: saved.confirmedMembership) == nil)
    }

    @Test func aFreeAccountIsConfirmedAsNotAMember() async throws {
        let server = Self.server(me: #"{"id":"Me000001","displayName":"Night Owl"}"#)
        let account = AccountRepository(api: server.api, session: TestSession(signedIn: true), offline: offline.store, network: TestNetwork())
        #expect(try await firstValue(of: account.confirmedMembership) { $0 != nil } == false)
    }

    @Test func signingOutForgetsTheConfirmedMembership() async throws {
        let session = TestSession(signedIn: true)
        let account = AccountRepository(api: Self.server().api, session: session, offline: offline.store, network: TestNetwork())
        _ = try await firstValue(of: account.confirmedMembership) { $0 != nil }

        session.state.send(false)

        _ = try await firstValue(of: account.confirmedMembership) { $0 == nil }
    }

    @Test func comingBackOnlineReloadsTheAccount() async throws {
        let server = Self.server()
        let network = TestNetwork(online: false)
        let account = AccountRepository(api: server.api, session: TestSession(signedIn: true), offline: offline.store, network: network)
        _ = try await eventually { account.currentMe }
        let loads = server.requests(method: "GET", path: "/profile/me").count

        // Back online, as often as it takes for the watcher (which starts after the first load) to see it.
        try await waitUntil {
            network.online.send(false)
            network.online.send(true)
            return server.requests(method: "GET", path: "/profile/me").count > loads
        }
    }

    @Test func theDeviceLanguageIsSentOnceWhenTheAccountHasNone() async throws {
        let server = Self.server()
        let account = AccountRepository(
            api: server.api,
            session: TestSession(signedIn: true),
            offline: offline.store,
            network: TestNetwork(),
            locale: brazilian
        )
        let patch = try await eventually { server.requests(method: "PATCH", path: "/profile").first }
        #expect(patch.bodyText == #"{"language":"pt-BR"}"#)
        try await waitUntil { account.currentMe?.language == "pt-BR" }

        _ = try await account.refresh()
        #expect(server.requests(method: "PATCH", path: "/profile").count == 1)
    }

    @Test func aLanguageChosenOnAnotherDeviceIsKept() async throws {
        let server = Self.server(me: #"{"id":"Me000001","displayName":"Night Owl","language":"en"}"#)
        let account = AccountRepository(
            api: server.api,
            session: TestSession(signedIn: true),
            offline: offline.store,
            network: TestNetwork(),
            locale: brazilian
        )
        _ = try await eventually { account.currentMe }
        try await waitUntil { await offline.store.read(.account, key: "profile-language", as: String.self) == "pt-BR" }
        #expect(server.requests(method: "PATCH", path: "/profile").isEmpty)
    }

    @Test func profileLanguagesFollowTheDesktopCodes() {
        #expect(AccountRepository.profileLanguage(Locale(identifier: "pt-PT")) == "pt-PT")
        #expect(AccountRepository.profileLanguage(Locale(identifier: "pt-BR")) == "pt-BR")
        #expect(AccountRepository.profileLanguage(Locale(identifier: "pt")) == "pt-BR")
        #expect(AccountRepository.profileLanguage(Locale(identifier: "es-MX")) == "es")
        #expect(AccountRepository.profileLanguage(Locale(identifier: "")) == "en")
    }

    @Test func onlyRefusedRequestsAreRejections() {
        #expect(AccountRepository.isRejection(APIError.http(status: 400, body: Data())))
        #expect(!AccountRepository.isRejection(APIError.http(status: 408, body: Data())))
        #expect(!AccountRepository.isRejection(APIError.http(status: 429, body: Data())))
        #expect(!AccountRepository.isRejection(APIError.http(status: 500, body: Data())))
        #expect(!AccountRepository.isRejection(APIError.offline))
    }
}
