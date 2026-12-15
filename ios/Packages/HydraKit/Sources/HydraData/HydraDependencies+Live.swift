import Foundation
import HydraNetwork

extension HydraDependencies {
    /// The real graph: one HTTP client for the API (signed by the session), the repositories on top.
    /// Each repository port replaces its `pending` argument with the live implementation.
    public static func live(environment: HydraEnvironment) -> HydraDependencies {
        // Shared, app-lifetime services (Android's @Singletons). Later repository ports build on
        // these locals: `api`, `session`, `offline`, `network`, `preferences`. `AccountRepository` and
        // `FeatureFlags` (HydraData/Network) are built here once by the first port that needs them.
        let preferences = UserDefaultsKeyValueStore()
        let offline = OfflineStore.live()
        let network = PathNetworkMonitor()
        let onboarding = PreferencesOnboardingRepository(store: preferences)

        // 1. Token endpoints, on a client with no token provider, so a refresh can't recurse.
        let authAPI = HydraAuthAPI(client: HTTPClient(environment: environment))
        // 2. The session, which signs and refreshes every API call below.
        let session = SessionManager(
            environment: environment,
            store: SecureSessionStore(storage: KeychainItem(), preferences: preferences),
            authAPI: authAPI,
            onboarding: onboarding,
            offline: offline
        )
        // 3. The API, signed by the session.
        let api = HydraAPI(client: HTTPClient(environment: environment, tokens: session))

        let pending = PendingRepository()
        return HydraDependencies(
            environment: environment,
            api: api,
            catalogue: pending,
            library: pending,
            librarySearchHistory: PreferencesLibrarySearchHistoryRepository(store: preferences),
            friends: pending,
            chat: pending,
            officialChat: pending,
            profile: pending,
            recompilations: pending,
            cloud: pending,
            leaderboards: pending,
            screenshots: pending,
            notifications: pending,
            displayPreferences: PreferencesDisplayRepository(store: preferences),
            searchHistory: PreferencesSearchHistoryRepository(store: preferences),
            settings: pending,
            session: session,
            onboarding: onboarding,
            networkMonitor: network
        )
    }
}
