import Foundation
import HydraModel
import HydraNetwork
import Synchronization

/// Leaderboards, play activity and streaks. Port of Android's `NetworkLeaderboardsRepository`.
public final class NetworkLeaderboardsRepository: LeaderboardsRepository {
    private static let playActivityWeeks = 53
    private static let dateLength = 10
    private static let cheating = "cheating"
    private static let reportSource = "leaderboard"

    private let api: HydraAPI
    private let session: any SessionRepository
    private let account: AccountRepository
    private let state: ValueBroadcast<LeaderboardFeatures>
    private let observations: [Task<Void, Never>]

    public init(api: HydraAPI, session: any SessionRepository, account: AccountRepository, featureFlags: FeatureFlags) {
        self.api = api
        self.session = session
        self.account = account
        let latest = Mutex((enabled: featureFlags.currentEnabled, known: featureFlags.currentKnown))
        let state = ValueBroadcast(Self.features(enabled: latest.withLock { $0.enabled }, known: latest.withLock { $0.known }))
        self.state = state
        let enabledStream = featureFlags.enabled
        let knownStream = featureFlags.known
        // Kotlin's `combine(enabled, known)`: recomputed whenever either side changes.
        let watchEnabled = Task {
            for await enabled in enabledStream {
                let (flags, known) = latest.withLock { value in
                    value.enabled = enabled
                    return (value.enabled, value.known)
                }
                state.send(Self.features(enabled: flags, known: known))
            }
        }
        let watchKnown = Task {
            for await known in knownStream {
                let (flags, now) = latest.withLock { value in
                    value.known = known
                    return (value.enabled, value.known)
                }
                state.send(Self.features(enabled: flags, known: now))
            }
        }
        observations = [watchEnabled, watchKnown]
    }

    deinit {
        for task in observations { task.cancel() }
    }

    public var features: AsyncStream<LeaderboardFeatures> { state.stream() }

    public var currentFeatures: LeaderboardFeatures { state.value }

    public func viewer() async throws -> LeaderboardUser? {
        guard let me = try await account.current() else { return nil }
        return LeaderboardUser(
            id: me.id,
            displayName: me.displayName,
            avatarUrl: me.profileImageUrl,
            bannerUrl: me.cloudExpiresAt() != nil ? me.backgroundImageUrl : nil
        )
    }

    public func globalBoards(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> LeaderboardBundle {
        let scope = allowed(scope)
        return try await boardsCall {
            try await api.leaderboards(
                window: period.apiValue,
                scope: scope.apiValue,
                take: LeaderboardsRepositoryConstants.fullBoardSize,
                neighbors: LeaderboardsRepositoryConstants.neighbors
            ).toModel()
        }
    }

    public func gameBoards(gameId: String, period: LeaderboardPeriod, scope: LeaderboardScope, take: Int) async throws -> LeaderboardBundle {
        guard LeaderboardsRepositoryConstants.hasBoard(gameId: gameId) else { return LeaderboardBundle(metrics: [], boards: [:]) }
        let scope = allowed(scope)
        return try await boardsCall {
            try await api.gameLeaderboards(
                shop: gameId.substringBefore(":"),
                objectId: Self.substringAfterColon(gameId),
                range: period.apiValue,
                scope: scope.apiValue,
                take: take,
                neighbors: LeaderboardsRepositoryConstants.neighbors
            ).toModel()
        }
    }

    public func myGames(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> [MyGameRanking] {
        let scope = allowed(scope)
        return try await boardsCall {
            let games = try await api.myLeaderboardGames(window: period.apiValue, scope: scope.apiValue).games ?? []
            var seen = Set<String>()
            var rankings: [MyGameRanking] = []
            for game in games where game.rank > 0 && !game.objectId.isBlank {
                let gameId = Game.id(shop: game.shop, objectId: game.objectId)
                guard seen.insert(gameId).inserted else { continue }
                rankings.append(MyGameRanking(
                    gameId: gameId,
                    title: game.title ?? "",
                    coverUrl: game.coverImageUrl,
                    heroUrl: game.heroImageUrl,
                    value: game.value ?? 0,
                    rank: game.rank,
                    total: game.total.flatMap { $0 >= game.rank ? $0 : nil },
                    leader: game.leader?.toModel(),
                    neighbors: (game.neighbors ?? []).toEntries()
                ))
            }
            return rankings
        }
    }

    public func playActivity() async throws -> PlayActivity {
        try await boardsCall {
            let dto = try await api.playActivity(weeks: Self.playActivityWeeks)
            return PlayActivity(
                currentStreak: dto.currentStreak ?? 0,
                bestStreak: dto.bestStreak ?? 0,
                playedToday: dto.playedToday ?? false,
                days: (dto.days ?? []).compactMap { day in
                    LocalDate(iso: String(day.date.prefix(Self.dateLength))).map {
                        PlayDay(date: $0, seconds: day.seconds ?? 0, games: day.games ?? [])
                    }
                }
            )
        }
    }

    public func friendStreaks() async throws -> [FriendStreak] {
        try await boardsCall {
            try await api.friendStreaks().friends?.map { friend in
                FriendStreak(
                    user: friend.user.toModel(),
                    days: friend.days ?? 0,
                    bestDays: friend.bestDays ?? 0,
                    active: friend.active ?? false,
                    online: friend.online ?? false
                )
            } ?? []
        }
    }

    public func report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) async throws -> LeaderboardReportResult {
        do {
            let game = context.gameId
            try await api.reportLeaderboardEntry(
                userId: entry.user.id,
                request: LeaderboardReportRequestDTO(
                    reason: Self.cheating,
                    description: description.trimmed.nonBlank,
                    context: LeaderboardReportContextDTO(
                        source: Self.reportSource,
                        metric: context.metric,
                        window: context.period.apiValue,
                        scope: context.scope.apiValue,
                        shop: game?.substringBefore(":"),
                        objectId: game.map(Self.substringAfterColon),
                        rank: entry.rank,
                        value: entry.value
                    )
                )
            )
            return .sent
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as APIError where error.status == 429 {
            return .rateLimited
        } catch {
            return .failed
        }
    }

    private func allowed(_ scope: LeaderboardScope) -> LeaderboardScope {
        session.currentSignedIn ? scope : .global
    }

    private func boardsCall<T>(_ block: () async throws -> T) async throws -> T {
        do {
            return try await block()
        } catch let error as APIError where error.status == 403 {
            throw LeaderboardUnavailableError()
        }
    }

    private static func features(enabled: Set<String>, known: Bool) -> LeaderboardFeatures {
        LeaderboardFeatures(
            known: known,
            enabled: enabled.contains(FeatureFlags.globalLeaderboards),
            extended: enabled.contains(FeatureFlags.gameLeaderboardsExtended),
            reports: enabled.contains(FeatureFlags.leaderboardReports)
        )
    }

    /// Kotlin's `substringAfter(':')`: the whole id when it has no colon.
    private static func substringAfterColon(_ value: String) -> String {
        value.firstIndex(of: ":").map { String(value[value.index(after: $0)...]) } ?? value
    }
}

extension LeaderboardBundleDTO {
    func toModel() -> LeaderboardBundle {
        var seen = Set<String>()
        let metrics = (self.metrics ?? []).filter { seen.insert($0.id).inserted }.map { $0.toModel() }
        return LeaderboardBundle(metrics: metrics, boards: (boards ?? [:]).mapValues { $0.toModel() })
    }
}

extension LeaderboardMetricDTO {
    func toModel() -> LeaderboardMetric {
        LeaderboardMetric(
            id: id,
            label: label.nonBlank ?? id,
            kind: id == LeaderboardMetric.streak || valueType == "days" ? .days : valueType == "duration" ? .duration : .count
        )
    }
}

extension LeaderboardBoardDTO {
    func toModel() -> Leaderboard {
        Leaderboard(
            entries: (entries ?? []).toEntries(),
            viewer: viewer.map { viewer in
                let rank = viewer.rank.flatMap { $0 > 0 ? $0 : nil }
                return LeaderboardViewer(
                    rank: rank,
                    value: viewer.value ?? 0,
                    toNext: viewer.toNext?.toModel(),
                    toTop: viewer.toTop?.toModel(),
                    rankChange: rank.flatMap { leaderboardRankChange(previousRank: viewer.previousRank, rank: $0) },
                    neighbors: (viewer.neighbors ?? []).toEntries()
                )
            },
            total: total ?? 0,
            weekStart: weekStart.flatMap(HydraDates.parse),
            weekEnd: weekEnd.flatMap(HydraDates.parse)
        )
    }
}

extension [LeaderboardEntryDTO] {
    /// Valid rows only, one per user, best rank first.
    func toEntries() -> [LeaderboardEntry] {
        var seen = Set<String>()
        let valid = filter { $0.rank > 0 && $0.value >= 0 && !$0.user.id.isBlank }.filter { seen.insert($0.user.id).inserted }
        return valid.enumerated()
            .sorted { $0.element.rank != $1.element.rank ? $0.element.rank < $1.element.rank : $0.offset < $1.offset }
            .map { item in
                let entry = item.element
                return LeaderboardEntry(
                    rank: entry.rank,
                    value: entry.value,
                    user: entry.user.toModel(),
                    rankChange: leaderboardRankChange(previousRank: entry.previousRank, rank: entry.rank)
                )
            }
    }
}

extension LeaderboardRankTargetDTO {
    func toModel() -> LeaderboardRankTarget { LeaderboardRankTarget(rank: rank, value: value) }
}

/// How many places up (positive) or down (negative) since the last period; nil without a past rank.
func leaderboardRankChange(previousRank: Int?, rank: Int) -> Int? {
    previousRank.flatMap { $0 > 0 ? $0 : nil }.map { $0 - rank }
}

extension LeaderboardUserDTO {
    func toModel() -> LeaderboardUser {
        LeaderboardUser(id: id, displayName: displayName ?? "", avatarUrl: profileImageUrl, bannerUrl: backgroundImageUrl)
    }
}
