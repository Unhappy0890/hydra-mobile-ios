import Foundation
import HydraNetwork

extension HydraDependencies {
    /// The real graph: one HTTP client for the API (signed by the session), the repositories on top.
    /// Each repository port replaces its `pending` argument with the live implementation.
    public static func live(environment: HydraEnvironment) -> HydraDependencies {
        let pending = PendingRepository()
        return HydraDependencies(
            environment: environment,
            catalogue: pending,
            library: pending,
            librarySearchHistory: pending,
            friends: pending,
            chat: pending,
            officialChat: pending,
            profile: pending,
            recompilations: pending,
            cloud: pending,
            leaderboards: pending,
            screenshots: pending,
            notifications: pending,
            displayPreferences: pending,
            searchHistory: pending,
            settings: pending,
            session: pending,
            onboarding: pending,
            networkMonitor: pending
        )
    }
}

/// Stand-in for repositories not ported yet. Delete once every argument above is live.
struct PendingRepository: CatalogueRepository, LibraryRepository, LibrarySearchHistoryRepository, FriendsRepository, ChatRepository, OfficialChatRepository, ProfileRepository, RecompilationsRepository, CloudRepository, LeaderboardsRepository, ScreenshotsRepository, NotificationsRepository, DisplayPreferencesRepository, SearchHistoryRepository, SettingsRepository, SessionRepository, OnboardingRepository, NetworkMonitor {}
