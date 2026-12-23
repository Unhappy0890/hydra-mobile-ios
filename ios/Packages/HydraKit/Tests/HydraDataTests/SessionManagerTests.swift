import Foundation
import HydraModel
import HydraNetwork
import HydraShared
import Synchronization
import Testing
@testable import HydraData

/// Port of Android's `SessionManagerTest`, plus refresh coalescing and the 401 → refresh → retry
/// path through `HTTPClient`.
@Suite struct SessionManagerTests {
    /// What the fake API answers, changeable per test.
    private final class Routes: Sendable {
        let refreshCount = Mutex(0)
        /// What `auth/refresh` answers; runs on the URL loading thread.
        let onRefresh = Mutex<@Sendable () -> StubResponse>({ .json(#"{"accessToken":"a2","expiresIn":3600}"#, status: 201) })
        /// What other API routes answer; by default they echo the token they were signed with.
        let onAPI = Mutex<@Sendable (StubRequest) -> StubResponse>({ .json($0.authorization ?? "anonymous") })

        func answer(_ request: StubRequest) -> StubResponse {
            switch request.path {
            case "/auth/refresh":
                refreshCount.withLock { $0 += 1 }
                return onRefresh.withLock { $0 }()
            case "/auth/logout":
                return StubResponse(status: 204, body: Data())
            default:
                return onAPI.withLock { $0 }(request)
            }
        }
    }

    private let routes = Routes()
    private let store = InMemorySessionStore()
    private let onboarding = FakeOnboarding()
    private let offline = testOfflineStore()
    /// The session manager's own client (refresh, logout), which signs nothing.
    private let auth = StubServer()

    private static let expired = AuthSession(accessToken: "a1", refreshToken: "r1", expiresAtMillis: 0)

    init() {
        auth.on(where: { _ in true }) { [routes] request in routes.answer(request) }
    }

    /// The app's API client: signs with `manager` and retries a 401 once after a refresh.
    private func api(_ manager: SessionManager) -> StubServer {
        let server = StubServer(tokens: manager)
        server.on(where: { _ in true }) { [routes] request in routes.answer(request) }
        return server
    }

    private var refreshes: Int { routes.refreshCount.withLock { $0 } }

    private func respondToRefresh(_ answer: @escaping @Sendable () -> StubResponse) {
        routes.onRefresh.withLock { $0 = answer }
    }

    private func respondToAPI(_ answer: @escaping @Sendable (StubRequest) -> StubResponse) {
        routes.onAPI.withLock { $0 = answer }
    }

    private static func refreshed(_ token: String) -> StubResponse {
        .json(#"{"accessToken":"\#(token)","expiresIn":3600}"#, status: 201)
    }

    private static func status(_ code: Int) -> StubResponse {
        .json(#"{"message":"auth/invalid-session"}"#, status: code)
    }

    private func manager(
        session: AuthSession? = AuthSession(accessToken: "a1", refreshToken: "r1", expiresAtMillis: .max),
        authClient: HTTPClient? = nil
    ) -> SessionManager {
        store.saved = session
        return SessionManager(
            environment: .staging,
            store: store,
            authAPI: HydraAuthAPI(client: authClient ?? auth.client),
            onboarding: onboarding,
            offline: offline.store,
            now: { 1_000 }
        )
    }

    // MARK: Android's SessionManagerTest

    @Test func loadsTheStoredSession() async {
        let manager = manager()
        #expect(await manager.accessToken() == "a1")
        #expect(manager.currentSignedIn)
        #expect(refreshes == 0)
    }

    @Test func refreshesAnExpiredTokenBeforeUsingIt() async {
        let manager = manager(session: Self.expired)
        #expect(await manager.accessToken() == "a2")
        #expect(auth.requests.map(\.bodyText) == [#"{"refreshToken":"r1"}"#])
        // The refresh token doesn't rotate; the new access token gets the usual 5 minute margin.
        #expect(store.saved == AuthSession(accessToken: "a2", refreshToken: "r1", expiresAtMillis: 1_000 + 3_600_000 - 300_000))
    }

    @Test func oneRefreshServesABurstOfExpiredRequestsWithoutDeadlocking() async throws {
        respondToRefresh {
            Thread.sleep(forTimeInterval: 0.2)
            return Self.refreshed("a2")
        }
        let manager = manager(session: Self.expired)
        let signed = api(manager).client
        let bodies = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<8 {
                group.addTask { try await signed.text(HTTPRequest(.get, "profile")) }
            }
            return try await group.reduce(into: []) { $0.append($1) }
        }
        #expect(bodies == Array(repeating: "Bearer a2", count: 8))
        #expect(refreshes == 1)
    }

    @Test func aDeadSessionSignsOutAndReturnsToOnboarding() async {
        respondToRefresh { Self.status(401) }
        let manager = manager(session: Self.expired)
        #expect(await manager.accessToken() == nil)
        #expect(!manager.currentSignedIn)
        #expect(store.saved == nil)
        #expect(onboarding.resets == 1)
    }

    @Test func aServerErrorKeepsTheSessionAndSendsTheStaleToken() async {
        respondToRefresh { Self.status(500) }
        let manager = manager(session: Self.expired)
        #expect(await manager.accessToken() == "a1")
        #expect(manager.currentSignedIn)
        #expect(store.saved == Self.expired)
    }

    @Test func beingOfflineKeepsTheSession() async {
        let manager = manager(session: Self.expired, authClient: unreachableClient())
        #expect(await manager.accessToken() == "a1")
        #expect(manager.currentSignedIn)
    }

    @Test func aRejectedTokenIsRefreshedEvenBeforeItExpires() async {
        let manager = manager()
        #expect(await manager.refreshAfterRejection("a1") == "a2")
        #expect(refreshes == 1)
    }

    @Test func aRejectionOfAnOlderTokenReusesTheNewerOne() async {
        let manager = manager(session: AuthSession(accessToken: "a2", refreshToken: "r1", expiresAtMillis: .max))
        #expect(await manager.refreshAfterRejection("a1") == "a2")
        #expect(refreshes == 0)
    }

    @Test func aRefreshThatLandsAfterSignOutIsDropped() async throws {
        let started = ValueBroadcast(false)
        let release = DispatchSemaphore(value: 0)
        respondToRefresh {
            started.send(true)
            _ = release.wait(timeout: .now() + 5)
            return Self.refreshed("a2")
        }
        let manager = manager(session: Self.expired)
        let caller = Task { await manager.accessToken() }
        try await waitUntil { started.value }

        await manager.signOut()
        release.signal()
        let result = await caller.value

        #expect(result == nil)
        #expect(!manager.currentSignedIn)
        #expect(store.saved == nil)
    }

    @Test func signOutWipesFirstThenEndsTheServerSession() async throws {
        let manager = manager()
        await manager.signOut()
        #expect(!manager.currentSignedIn)
        #expect(store.saved == nil)
        #expect(onboarding.resets == 1)
        let logout = try await eventually { auth.requests(method: "POST", path: "/auth/logout").first }
        #expect(logout.authorization == "Bearer a1")
    }

    @Test func signingOutForgetsTheOfflineCopies() async {
        await offline.store.write(.account, key: "me", value: "Night Owl")
        let manager = manager()

        await manager.signOut()

        #expect(await offline.store.read(.account, key: "me", as: String.self) == nil)
    }

    @Test func startingSignedOutKeepsTheOfflineCopies() async throws {
        await offline.store.write(.account, key: "me", value: "Night Owl")

        // Signed out until the stored session loads: that's not a sign-out.
        let manager = manager(session: nil)
        try await waitUntil { await manager.restored.first { $0 } == true }
        #expect(await manager.accessToken() == nil)

        #expect(await offline.store.read(.account, key: "me", as: String.self) == "Night Owl")
        // No stored session: back to onboarding, which has the sign-in.
        #expect(onboarding.resets == 1)
    }

    @Test func signInStoresTheCallbackTokens() async {
        let manager = manager(session: nil)
        #expect(await manager.accessToken() == nil)
        #expect(!manager.currentSignedIn)
        let payload = base64(#"{"accessToken":"a9","refreshToken":"r9","expiresIn":3600}"#)
        #expect(await manager.completeSignIn(callbackURL: "hydralauncher://auth?payload=\(payload)"))
        #expect(manager.currentSignedIn)
        #expect(store.saved?.refreshToken == "r9")
        #expect(await manager.accessToken() == "a9")
    }

    @Test func onlyTheAuthPageAndItsSocialSignInStayInTheSheet() {
        let manager = manager()
        #expect(manager.isSignInHost(HydraEnvironment.staging.authURL.host()!))
        #expect(manager.isSignInHost("discord.com"))
        #expect(manager.isSignInHost("steamcommunity.com"))
        #expect(!manager.isSignInHost("hydralauncher.gg"))
        #expect(!manager.isSignInHost("evil-discord.com"))
    }

    // MARK: Beyond Android's tests

    @Test func concurrentCallersShareOneRefresh() async {
        respondToRefresh {
            Thread.sleep(forTimeInterval: 0.1)
            return Self.refreshed("a2")
        }
        let manager = manager(session: Self.expired)
        let tokens = await withTaskGroup(of: String?.self) { group in
            for index in 0..<20 {
                group.addTask {
                    index.isMultiple(of: 2) ? await manager.accessToken() : await manager.refreshAfterRejection("a1")
                }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(tokens == Array(repeating: "a2", count: 20))
        #expect(refreshes == 1)
    }

    @Test func a401IsRefreshedOnceAndRetriedThroughTheClient() async throws {
        respondToAPI { request in request.authorization == "Bearer a2" ? .json("fresh") : .json("", status: 401) }
        let manager = manager()
        let api = api(manager)
        let body = try await api.client.text(HTTPRequest(.get, "profile/me"))
        #expect(body == "fresh")
        #expect(refreshes == 1)
        #expect(api.requests(method: "GET", path: "/profile/me").map(\.authorization) == ["Bearer a1", "Bearer a2"])
        #expect(store.saved?.accessToken == "a2")
    }

    @Test func aSecond401GivesUpWithoutAnotherRefresh() async {
        respondToAPI { _ in .json("", status: 401) }
        let manager = manager()
        let api = api(manager)
        await #expect(throws: APIError.self) {
            try await api.client.send(HTTPRequest(.get, "profile/me"))
        }
        #expect(refreshes == 1)
        #expect(api.requests(method: "GET", path: "/profile/me").count == 2)
        // The refresh worked; only that request was refused, so the session stays.
        #expect(manager.currentSignedIn)
    }

    @Test func a401WhenTheSessionIsDeadSignsOut() async {
        respondToAPI { _ in .json("", status: 401) }
        respondToRefresh { Self.status(401) }
        let manager = manager()
        await #expect(throws: APIError.self) {
            try await api(manager).client.send(HTTPRequest(.get, "profile/me"))
        }
        #expect(!manager.currentSignedIn)
        #expect(onboarding.resets == 1)
    }

    @Test func signedOutRequestsGoOutUnsigned() async throws {
        let manager = manager(session: nil)
        let body = try await api(manager).client.text(HTTPRequest(.get, "catalogue/hot"))
        #expect(body == "anonymous")
        #expect(refreshes == 0)
    }

    @Test func signInURLsCarryTheLanguageAndTheToken() async throws {
        let manager = manager(session: AuthSession(accessToken: "a b+c", refreshToken: "r1", expiresAtMillis: .max))
        #expect(manager.signInURL(language: "pt").absoluteString == "https://auth-staging.hydralauncher.gg/?lng=pt")
        let url = try #require(await manager.accountUpdateURL(page: .password, language: "pt-BR"))
        #expect(url.absoluteString == "https://auth-staging.hydralauncher.gg/update-password?lng=pt-BR&token=a%20b%2Bc")
        #expect(manager.isAccountUpdatedCallback("hydralauncher://update-account?done=1"))
        #expect(!manager.isAccountUpdatedCallback("hydralauncher://auth?payload=x"))
    }

    @Test func noAccountPageWhenSignedOut() async {
        let manager = manager(session: nil)
        #expect(await manager.accountUpdateURL(page: .email, language: "en") == nil)
    }

    @Test func signedInStreamsOnlyChanges() async throws {
        let manager = manager(session: nil)
        #expect(await manager.accessToken() == nil)
        let seen = ValueBroadcast<[Bool]>([])
        let watcher = Task {
            for await signedIn in manager.signedIn { seen.update { $0.append(signedIn) } }
        }
        try await waitUntil { seen.value == [false] }
        let payload = base64(#"{"accessToken":"a9","refreshToken":"r9","expiresIn":3600}"#)
        _ = await manager.completeSignIn(callbackURL: "hydralauncher://auth?payload=\(payload)")
        try await waitUntil { seen.value == [false, true] }
        // Signing in again (or refreshing) while signed in doesn't emit another `true`.
        _ = await manager.completeSignIn(callbackURL: "hydralauncher://auth?payload=\(payload)")
        await manager.signOut()
        try await waitUntil { seen.value.count == 3 }
        #expect(seen.value == [false, true, false])
        watcher.cancel()
    }
}
