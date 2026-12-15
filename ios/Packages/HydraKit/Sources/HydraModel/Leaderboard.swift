import Foundation

public enum LeaderboardPeriod: String, Sendable, CaseIterable {
    case week = "week"
    case allTime = "all"

    public var apiValue: String { rawValue }
}

public enum LeaderboardScope: String, Sendable, CaseIterable {
    case global = "global"
    case friends = "friends"

    public var apiValue: String { rawValue }
}

public enum LeaderboardValueKind: String, Sendable, CaseIterable { case duration, count, days }

public struct LeaderboardMetric: Sendable, Hashable {
    public var id: String
    public var label: String
    public var kind: LeaderboardValueKind

    public init(id: String, label: String, kind: LeaderboardValueKind) {
        self.id = id
        self.label = label
        self.kind = kind
    }

    public static let playtime = "playtime"
    public static let games = "games"
    public static let achievements = "achievements"
    public static let streak = "streak"
}

public struct LeaderboardUser: Sendable, Hashable {
    public var id: String
    public var displayName: String
    public var avatarUrl: String?
    public var bannerUrl: String?

    public init(id: String, displayName: String, avatarUrl: String?, bannerUrl: String?) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.bannerUrl = bannerUrl
    }

    /// A banner is a Hydra Cloud perk, so having one marks a subscriber.
    public func toSummary() -> UserSummary {
        UserSummary(id: id, displayName: displayName, avatarUrl: avatarUrl, isCloudSubscriber: bannerUrl != nil)
    }
}

public struct LeaderboardEntry: Sendable, Hashable {
    public var rank: Int
    public var value: Double
    public var user: LeaderboardUser
    public var rankChange: Int?

    public init(rank: Int, value: Double, user: LeaderboardUser, rankChange: Int? = nil) {
        self.rank = rank
        self.value = value
        self.user = user
        self.rankChange = rankChange
    }
}

public struct LeaderboardRankTarget: Sendable, Hashable {
    public var rank: Int
    public var value: Double

    public init(rank: Int, value: Double) {
        self.rank = rank
        self.value = value
    }
}

public struct LeaderboardViewer: Sendable, Hashable {
    public var rank: Int?
    public var value: Double
    public var toNext: LeaderboardRankTarget?
    public var toTop: LeaderboardRankTarget?
    public var rankChange: Int?
    /// Entries around the viewer on the board, for the "your neighbourhood" rows.
    public var neighbors: [LeaderboardEntry]

    public init(
        rank: Int?,
        value: Double,
        toNext: LeaderboardRankTarget?,
        toTop: LeaderboardRankTarget?,
        rankChange: Int? = nil,
        neighbors: [LeaderboardEntry] = []
    ) {
        self.rank = rank
        self.value = value
        self.toNext = toNext
        self.toTop = toTop
        self.rankChange = rankChange
        self.neighbors = neighbors
    }
}

public struct Leaderboard: Sendable, Hashable {
    public var entries: [LeaderboardEntry]
    public var viewer: LeaderboardViewer?
    public var total: Int
    public var weekStart: Date?
    public var weekEnd: Date?

    public init(
        entries: [LeaderboardEntry],
        viewer: LeaderboardViewer?,
        total: Int,
        weekStart: Date?,
        weekEnd: Date?
    ) {
        self.entries = entries
        self.viewer = viewer
        self.total = total
        self.weekStart = weekStart
        self.weekEnd = weekEnd
    }
}

public struct LeaderboardBundle: Sendable, Hashable {
    public var metrics: [LeaderboardMetric]
    public var boards: [String: Leaderboard]

    public init(metrics: [LeaderboardMetric], boards: [String: Leaderboard]) {
        self.metrics = metrics
        self.boards = boards
    }
}

public struct MyGameRanking: Sendable, Hashable {
    public var gameId: String
    public var title: String
    public var coverUrl: String?
    public var heroUrl: String?
    public var value: Double
    public var rank: Int
    public var total: Int?
    public var leader: LeaderboardUser?
    public var neighbors: [LeaderboardEntry]

    public init(
        gameId: String,
        title: String,
        coverUrl: String?,
        heroUrl: String?,
        value: Double,
        rank: Int,
        total: Int?,
        leader: LeaderboardUser?,
        neighbors: [LeaderboardEntry]
    ) {
        self.gameId = gameId
        self.title = title
        self.coverUrl = coverUrl
        self.heroUrl = heroUrl
        self.value = value
        self.rank = rank
        self.total = total
        self.leader = leader
        self.neighbors = neighbors
    }
}

public struct PlayActivity: Sendable, Hashable {
    public var currentStreak: Int
    public var bestStreak: Int
    public var playedToday: Bool
    public var days: [PlayDay]

    public init(currentStreak: Int, bestStreak: Int, playedToday: Bool, days: [PlayDay]) {
        self.currentStreak = currentStreak
        self.bestStreak = bestStreak
        self.playedToday = playedToday
        self.days = days
    }
}

/// A calendar day with no time or zone, as the API sends play activity (Kotlin's `java.time.LocalDate`).
/// Swift has no equivalent, and `Date` would drag a time zone into a value that has none.
public struct LocalDate: Sendable, Hashable, Comparable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// Parses `yyyy-MM-dd`, ignoring anything after a `T` so a full ISO timestamp works too.
    /// Returns nil for anything else, including dates that don't exist (like `2025-02-30`).
    public init?(iso: String) {
        let datePart = iso.split(separator: "T", maxSplits: 1, omittingEmptySubsequences: false)[0]
        let parts = datePart.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), day >= 1, day <= Self.daysIn(month: month, year: year)
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    public var iso: String {
        func pad(_ value: Int, _ width: Int) -> String {
            let digits = String(value)
            return String(repeating: "0", count: max(width - digits.count, 0)) + digits
        }
        return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
    }

    public static func < (lhs: LocalDate, rhs: LocalDate) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    private static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2: (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: 30
        default: 31
        }
    }
}

public struct PlayDay: Sendable, Hashable {
    public var date: LocalDate
    public var seconds: Int64
    public var games: [String]

    public init(date: LocalDate, seconds: Int64, games: [String]) {
        self.date = date
        self.seconds = seconds
        self.games = games
    }
}

public struct FriendStreak: Sendable, Hashable {
    public var user: LeaderboardUser
    public var days: Int
    public var bestDays: Int
    public var active: Bool
    public var online: Bool

    public init(user: LeaderboardUser, days: Int, bestDays: Int, active: Bool, online: Bool) {
        self.user = user
        self.days = days
        self.bestDays = bestDays
        self.active = active
        self.online = online
    }
}

public struct LeaderboardFeatures: Sendable, Hashable {
    public var known: Bool
    public var enabled: Bool
    public var extended: Bool
    public var reports: Bool

    public init(known: Bool, enabled: Bool, extended: Bool, reports: Bool) {
        self.known = known
        self.enabled = enabled
        self.extended = extended
        self.reports = reports
    }
}

public struct LeaderboardReportContext: Sendable, Hashable {
    public var metric: String
    public var period: LeaderboardPeriod
    public var scope: LeaderboardScope
    public var gameId: String?

    public init(metric: String, period: LeaderboardPeriod, scope: LeaderboardScope, gameId: String?) {
        self.metric = metric
        self.period = period
        self.scope = scope
        self.gameId = gameId
    }
}

public enum LeaderboardReportResult: String, Sendable, CaseIterable { case sent, rateLimited, failed }

/// Kotlin's `LeaderboardUnavailableException`.
public struct LeaderboardUnavailableError: Error, Sendable, Hashable, LocalizedError {
    public let message = "Leaderboards are not enabled for this account"

    public init() {}

    public var errorDescription: String? { message }
}
