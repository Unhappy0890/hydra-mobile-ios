#if DEBUG
import Foundation
import HydraData
import HydraModel

/// `-HydraOpen leaderboards.<state>` (Debug only): load states the simulator can't reach on the
/// fakes, so they can be screenshotted. Every ranking screen reads it:
/// - `leaderboards.loading`: boards, games and stats never arrive (skeletons)
/// - `leaderboards.failed`: every load fails ("Couldn't load this ranking", Try again)
/// - `leaderboards.unavailable`: rankings switched off for the account
/// - `leaderboards.empty`: boards with nobody on them, no games, no friend streaks
/// - `leaderboards.report`: the report sheet over a board (opened by `LeaderboardScreen`)
enum DebugLeaderboardState: String {
    case loading, failed, unavailable, empty

    static var requested: DebugLeaderboardState? {
        guard let open = UserDefaults.standard.string(forKey: "HydraOpen"), open.hasPrefix("leaderboards.") else { return nil }
        return DebugLeaderboardState(rawValue: String(open.dropFirst("leaderboards.".count)))
    }

    /// `repository` as the requested state needs it, or unchanged.
    static func wrap(_ repository: any LeaderboardsRepository) -> any LeaderboardsRepository {
        requested.map { DebugLeaderboardsRepository(base: repository, state: $0) } ?? repository
    }
}

private struct DebugFailure: Error {}

private struct DebugLeaderboardsRepository: LeaderboardsRepository {
    let base: any LeaderboardsRepository
    let state: DebugLeaderboardState

    var features: AsyncStream<LeaderboardFeatures> {
        guard state == .unavailable else { return base.features }
        return AsyncStream { continuation in
            continuation.yield(currentFeatures)
            continuation.onTermination = { _ in }
        }
    }

    var currentFeatures: LeaderboardFeatures {
        state == .unavailable ? LeaderboardFeatures(known: true, enabled: false, extended: false, reports: false) : base.currentFeatures
    }

    func viewer() async throws -> LeaderboardUser? { try await base.viewer() }

    func globalBoards(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> LeaderboardBundle {
        try await shaped { try await base.globalBoards(period: period, scope: scope) } empty: { $0.emptied }
    }

    func gameBoards(gameId: String, period: LeaderboardPeriod, scope: LeaderboardScope, take: Int) async throws -> LeaderboardBundle {
        try await shaped { try await base.gameBoards(gameId: gameId, period: period, scope: scope, take: take) } empty: { $0.emptied }
    }

    func myGames(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> [MyGameRanking] {
        try await shaped { try await base.myGames(period: period, scope: scope) } empty: { _ in [] }
    }

    func playActivity() async throws -> PlayActivity {
        try await shaped { try await base.playActivity() } empty: { PlayActivity(currentStreak: 0, bestStreak: 0, playedToday: false, days: []) }
    }

    func friendStreaks() async throws -> [FriendStreak] {
        try await shaped { try await base.friendStreaks() } empty: { _ in [] }
    }

    func report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) async throws -> LeaderboardReportResult {
        try await base.report(entry: entry, context: context, description: description)
    }

    private func shaped<Value: Sendable>(_ load: () async throws -> Value, empty: (Value) -> Value) async throws -> Value {
        switch state {
        case .loading:
            try await Task.sleep(for: .seconds(3_600))
            throw CancellationError()
        case .failed: throw DebugFailure()
        case .unavailable: throw LeaderboardUnavailableError()
        case .empty: return empty(try await load())
        }
    }

    private func shaped<Value: Sendable>(_ load: () async throws -> Value, empty: () -> Value) async throws -> Value {
        try await shaped(load) { _ in empty() }
    }
}

private extension LeaderboardBundle {
    /// The same metrics with nobody on any board.
    var emptied: LeaderboardBundle {
        LeaderboardBundle(metrics: metrics, boards: boards.mapValues {
            Leaderboard(entries: [], viewer: nil, total: 0, weekStart: $0.weekStart, weekEnd: $0.weekEnd)
        })
    }
}
#endif
