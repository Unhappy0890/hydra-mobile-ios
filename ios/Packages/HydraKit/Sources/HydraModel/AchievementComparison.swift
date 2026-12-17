public struct AchievementComparison: Sendable, Hashable {
    public var pointsTotal: Int
    public var owner: ComparedPlayer?
    public var target: ComparedPlayer
    public var achievements: [ComparedAchievement]

    public init(pointsTotal: Int, owner: ComparedPlayer?, target: ComparedPlayer, achievements: [ComparedAchievement]) {
        self.pointsTotal = pointsTotal
        self.owner = owner
        self.target = target
        self.achievements = achievements
    }
}

public struct ComparedPlayer: Sendable, Hashable {
    public var name: String
    public var avatarUrl: String?
    public var unlocked: Int
    public var total: Int
    public var points: Int?

    public init(name: String, avatarUrl: String?, unlocked: Int, total: Int, points: Int?) {
        self.name = name
        self.avatarUrl = avatarUrl
        self.unlocked = unlocked
        self.total = total
        self.points = points
    }
}

public struct ComparedAchievement: Sendable, Hashable {
    public var key: String
    public var name: String
    public var description: String?
    public var iconUrl: String?
    public var hidden: Bool
    public var points: Int?
    public var rarityPercent: Double?
    public var set: AchievementSet?
    public var mine: ComparedUnlock?
    public var theirs: ComparedUnlock

    public init(
        key: String,
        name: String,
        description: String?,
        iconUrl: String?,
        hidden: Bool,
        points: Int?,
        rarityPercent: Double?,
        set: AchievementSet?,
        mine: ComparedUnlock?,
        theirs: ComparedUnlock
    ) {
        self.key = key
        self.name = name
        self.description = description
        self.iconUrl = iconUrl
        self.hidden = hidden
        self.points = points
        self.rarityPercent = rarityPercent
        self.set = set
        self.mine = mine
        self.theirs = theirs
    }
}

public struct ComparedUnlock: Sendable, Hashable {
    public var unlocked: Bool
    /// Epoch millis.
    public var at: Int64?
    /// Epoch millis.
    public var hardcoreAt: Int64?

    public init(unlocked: Bool, at: Int64?, hardcoreAt: Int64?) {
        self.unlocked = unlocked
        self.at = at
        self.hardcoreAt = hardcoreAt
    }
}

public enum ComparisonResult: Sendable, Hashable {
    case ready(comparison: AchievementComparison)
    case gameHidden
    case needsCloud
    case profileHidden
}
