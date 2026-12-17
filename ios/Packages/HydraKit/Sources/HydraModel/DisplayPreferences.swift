import Foundation

/// How the app shows things on this device, kept by `DisplayPreferencesRepository`.
public struct DisplayPreferences: Sendable, Hashable {
    public var librarySort: String?
    public var libraryView: String?
    public var showHiddenAchievementDescriptions: Bool
    public var hideCommunityScreenshots: Bool
    public var reviewPromptDismissedAt: Int64
    public var libraryFavoritesFirst: Bool
    public var hideClassicsBookmark: Bool
    public var classicsUseHeroLayout: Bool
    public var autoplayTrailers: TrailerAutoplay
    public var disableMatureContentAlert: Bool
    public var leaderboardPeriod: LeaderboardPeriod
    public var leaderboardScope: LeaderboardScope
    public var usageAnalytics: Bool

    public init(
        librarySort: String? = nil,
        libraryView: String? = nil,
        showHiddenAchievementDescriptions: Bool = false,
        hideCommunityScreenshots: Bool = false,
        reviewPromptDismissedAt: Int64 = 0,
        libraryFavoritesFirst: Bool = true,
        hideClassicsBookmark: Bool = false,
        classicsUseHeroLayout: Bool = false,
        autoplayTrailers: TrailerAutoplay = .wifiOnly,
        disableMatureContentAlert: Bool = false,
        leaderboardPeriod: LeaderboardPeriod = .week,
        leaderboardScope: LeaderboardScope = .global,
        usageAnalytics: Bool = true
    ) {
        self.librarySort = librarySort
        self.libraryView = libraryView
        self.showHiddenAchievementDescriptions = showHiddenAchievementDescriptions
        self.hideCommunityScreenshots = hideCommunityScreenshots
        self.reviewPromptDismissedAt = reviewPromptDismissedAt
        self.libraryFavoritesFirst = libraryFavoritesFirst
        self.hideClassicsBookmark = hideClassicsBookmark
        self.classicsUseHeroLayout = classicsUseHeroLayout
        self.autoplayTrailers = autoplayTrailers
        self.disableMatureContentAlert = disableMatureContentAlert
        self.leaderboardPeriod = leaderboardPeriod
        self.leaderboardScope = leaderboardScope
        self.usageAnalytics = usageAnalytics
    }
}

public enum TrailerAutoplay: String, Sendable, CaseIterable {
    case off
    case wifiOnly
    case always
}
