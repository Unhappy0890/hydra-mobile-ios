import Foundation
import HydraModel
import HydraNetwork

/// A session that never talks to the network. Sign-in completes immediately.
public final class FakeSessionRepository: SessionRepository {
    private let state: ValueBroadcast<Bool>

    public init(signedIn: Bool = true) {
        state = ValueBroadcast(signedIn)
    }

    public var signedIn: AsyncStream<Bool> { state.stream() }
    public var currentSignedIn: Bool { state.value }
    public var restored: AsyncStream<Bool> { AsyncStream { $0.yield(true); $0.finish() } }

    public func signInURL(language: String) -> URL { URL(string: "https://auth-staging.hydralauncher.gg")! }
    public func accountUpdateURL(page: AccountPage, language: String) async -> URL? { nil }
    public func isAccountUpdatedCallback(_ url: String) -> Bool { false }
    public func isSignInHost(_ host: String) -> Bool { true }
    public func isAuthCallback(_ url: String) -> Bool { url.hasPrefix("hydralauncher://auth") }
    public func completeSignIn(callbackURL: String) async -> Bool { state.send(true); return true }
    public func signOut() async { state.send(false) }
}

/// Connectivity you set by hand, for previews of the offline states.
public final class FakeNetworkMonitor: NetworkMonitor {
    private let online: ValueBroadcast<Bool>
    private let metered: ValueBroadcast<Bool>

    public init(online: Bool = true, unmetered: Bool = true) {
        self.online = ValueBroadcast(online)
        self.metered = ValueBroadcast(unmetered)
    }

    public var isOnline: AsyncStream<Bool> { online.stream() }
    public var currentIsOnline: Bool { online.value }
    public func isUnmetered() -> Bool { metered.value }
    public var unmetered: AsyncStream<Bool> { metered.stream() }

    public func setOnline(_ value: Bool) { online.send(value) }
}

extension HydraDependencies {
    /// Every repository backed by in-memory fakes with `FakeData`: for SwiftUI previews, view-model
    /// tests, and running the app with `-HydraFakes YES` to see screens without a server.
    public static func fake(signedIn: Bool = true, online: Bool = true, onboarded: Bool = true) -> HydraDependencies {
        let preferences = InMemoryKeyValueStore()
        preferences.set(onboarded, forKey: "hydra_app.onboarding_completed")
        let onboarding = PreferencesOnboardingRepository(store: preferences)
        let session = FakeSessionRepository(signedIn: signedIn)
        return HydraDependencies(
            environment: .staging,
            api: HydraAPI(client: HTTPClient(environment: .staging)),
            catalogue: FakeCatalogueRepository(),
            library: FakeLibraryRepository(),
            librarySearchHistory: PreferencesLibrarySearchHistoryRepository(store: preferences),
            friends: FakeFriendsRepository(),
            chat: FakeChatRepository(),
            officialChat: FakeOfficialChatRepository(),
            profile: FakeProfileRepository(),
            recompilations: FakeRecompilationsRepository(),
            cloud: FakeCloudRepository(),
            leaderboards: FakeLeaderboardsRepository(),
            screenshots: FakeScreenshotsRepository(),
            notifications: FakeNotificationsRepository(),
            displayPreferences: PreferencesDisplayRepository(store: preferences),
            searchHistory: PreferencesSearchHistoryRepository(store: preferences),
            settings: FakeSettingsRepository(),
            session: session,
            onboarding: onboarding,
            networkMonitor: FakeNetworkMonitor(online: online),
            push: FakePushRepository(session: session)
        )
    }
}
