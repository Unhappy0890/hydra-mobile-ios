import Foundation

public struct LeaderboardBundleDTO: Decodable, Sendable {
    public let metrics: [LeaderboardMetricDTO]?
    public let boards: [String: LeaderboardBoardDTO]?

    public init(metrics: [LeaderboardMetricDTO]? = nil, boards: [String: LeaderboardBoardDTO]? = nil) {
        self.metrics = metrics
        self.boards = boards
    }
}

public struct LeaderboardMetricDTO: Decodable, Sendable {
    public let id: String
    public let label: String?
    public let valueType: String?

    public init(id: String, label: String? = nil, valueType: String? = nil) {
        self.id = id
        self.label = label
        self.valueType = valueType
    }
}

public struct LeaderboardBoardDTO: Decodable, Sendable {
    public let entries: [LeaderboardEntryDTO]?
    public let viewer: LeaderboardViewerDTO?
    public let total: Int?
    public let weekStart: String?
    public let weekEnd: String?

    public init(
        entries: [LeaderboardEntryDTO]? = nil,
        viewer: LeaderboardViewerDTO? = nil,
        total: Int? = nil,
        weekStart: String? = nil,
        weekEnd: String? = nil
    ) {
        self.entries = entries
        self.viewer = viewer
        self.total = total
        self.weekStart = weekStart
        self.weekEnd = weekEnd
    }
}

public struct LeaderboardEntryDTO: Decodable, Sendable {
    public let rank: Int
    public let value: Double
    public let user: LeaderboardUserDTO
    public let previousRank: Int?

    public init(rank: Int, value: Double, user: LeaderboardUserDTO, previousRank: Int? = nil) {
        self.rank = rank
        self.value = value
        self.user = user
        self.previousRank = previousRank
    }
}

public struct LeaderboardUserDTO: Decodable, Sendable {
    public let id: String
    public let displayName: String?
    public let profileImageUrl: String?
    public let backgroundImageUrl: String?

    public init(
        id: String,
        displayName: String? = nil,
        profileImageUrl: String? = nil,
        backgroundImageUrl: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
        self.backgroundImageUrl = backgroundImageUrl
    }
}

public struct LeaderboardViewerDTO: Decodable, Sendable {
    public let rank: Int?
    public let value: Double?
    public let toNext: LeaderboardRankTargetDTO?
    public let toTop: LeaderboardRankTargetDTO?
    public let previousRank: Int?
    public let neighbors: [LeaderboardEntryDTO]?

    public init(
        rank: Int? = nil,
        value: Double? = nil,
        toNext: LeaderboardRankTargetDTO? = nil,
        toTop: LeaderboardRankTargetDTO? = nil,
        previousRank: Int? = nil,
        neighbors: [LeaderboardEntryDTO]? = nil
    ) {
        self.rank = rank
        self.value = value
        self.toNext = toNext
        self.toTop = toTop
        self.previousRank = previousRank
        self.neighbors = neighbors
    }
}

public struct LeaderboardRankTargetDTO: Decodable, Sendable {
    public let rank: Int
    public let value: Double

    public init(rank: Int, value: Double) {
        self.rank = rank
        self.value = value
    }
}

public struct LeaderboardMyGamesDTO: Decodable, Sendable {
    public let games: [LeaderboardMyGameDTO]?

    public init(games: [LeaderboardMyGameDTO]? = nil) {
        self.games = games
    }
}

public struct LeaderboardMyGameDTO: Decodable, Sendable {
    public let shop: String
    public let objectId: String
    public let title: String?
    public let coverImageUrl: String?
    public let heroImageUrl: String?
    public let value: Double?
    public let rank: Int
    public let total: Int?
    public let leader: LeaderboardUserDTO?
    public let neighbors: [LeaderboardEntryDTO]?

    public init(
        shop: String,
        objectId: String,
        title: String? = nil,
        coverImageUrl: String? = nil,
        heroImageUrl: String? = nil,
        value: Double? = nil,
        rank: Int,
        total: Int? = nil,
        leader: LeaderboardUserDTO? = nil,
        neighbors: [LeaderboardEntryDTO]? = nil
    ) {
        self.shop = shop
        self.objectId = objectId
        self.title = title
        self.coverImageUrl = coverImageUrl
        self.heroImageUrl = heroImageUrl
        self.value = value
        self.rank = rank
        self.total = total
        self.leader = leader
        self.neighbors = neighbors
    }
}

public struct PlayActivityDTO: Decodable, Sendable {
    public let currentStreak: Int?
    public let bestStreak: Int?
    public let playedToday: Bool?
    public let days: [PlayActivityDayDTO]?

    public init(
        currentStreak: Int? = nil,
        bestStreak: Int? = nil,
        playedToday: Bool? = nil,
        days: [PlayActivityDayDTO]? = nil
    ) {
        self.currentStreak = currentStreak
        self.bestStreak = bestStreak
        self.playedToday = playedToday
        self.days = days
    }
}

public struct PlayActivityDayDTO: Decodable, Sendable {
    public let date: String
    public let seconds: Int64?
    public let games: [String]?

    public init(date: String, seconds: Int64? = nil, games: [String]? = nil) {
        self.date = date
        self.seconds = seconds
        self.games = games
    }
}

public struct FriendStreaksDTO: Decodable, Sendable {
    public let friends: [FriendStreakDTO]?

    public init(friends: [FriendStreakDTO]? = nil) {
        self.friends = friends
    }
}

public struct FriendStreakDTO: Decodable, Sendable {
    public let user: LeaderboardUserDTO
    public let days: Int?
    public let bestDays: Int?
    public let active: Bool?
    public let online: Bool?

    public init(
        user: LeaderboardUserDTO,
        days: Int? = nil,
        bestDays: Int? = nil,
        active: Bool? = nil,
        online: Bool? = nil
    ) {
        self.user = user
        self.days = days
        self.bestDays = bestDays
        self.active = active
        self.online = online
    }
}

public struct LeaderboardReportRequestDTO: Codable, Sendable {
    public let reason: String
    public let description: String?
    public let context: LeaderboardReportContextDTO

    public init(reason: String, description: String? = nil, context: LeaderboardReportContextDTO) {
        self.reason = reason
        self.description = description
        self.context = context
    }
}

public struct LeaderboardReportContextDTO: Codable, Sendable {
    public let source: String
    public let metric: String
    public let window: String
    public let scope: String
    public let shop: String?
    public let objectId: String?
    public let rank: Int
    public let value: Double

    public init(
        source: String,
        metric: String,
        window: String,
        scope: String,
        shop: String? = nil,
        objectId: String? = nil,
        rank: Int,
        value: Double
    ) {
        self.source = source
        self.metric = metric
        self.window = window
        self.scope = scope
        self.shop = shop
        self.objectId = objectId
        self.rank = rank
        self.value = value
    }
}
