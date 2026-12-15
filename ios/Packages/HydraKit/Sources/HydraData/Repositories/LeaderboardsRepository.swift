import Foundation
import HydraModel

/// Leaderboards, play activity and streaks. Port of Android's `LeaderboardsRepository` in
/// core/data/.../repository/Repositories.kt.
public protocol LeaderboardsRepository: Sendable {
    /// Kotlin's `features: StateFlow`; replays the current value.
    var features: AsyncStream<LeaderboardFeatures> { get }
    var currentFeatures: LeaderboardFeatures { get }

    func viewer() async throws -> LeaderboardUser?

    func globalBoards(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> LeaderboardBundle

    func gameBoards(gameId: String, period: LeaderboardPeriod, scope: LeaderboardScope, take: Int) async throws -> LeaderboardBundle

    func myGames(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> [MyGameRanking]

    func playActivity() async throws -> PlayActivity

    func friendStreaks() async throws -> [FriendStreak]

    func report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) async throws -> LeaderboardReportResult
}

/// Kotlin's `LeaderboardsRepository.Companion`.
public enum LeaderboardsRepositoryConstants {
    public static let boardShops: Set<String> = ["steam", "epic", "launchbox"]
    public static let fullBoardSize = 100
    public static let cardBoardSize = 10
    public static let neighbors = 3

    /// Whether `gameId` (`shop:objectId`) is on a shop that has per-game boards.
    public static func hasBoard(gameId: String) -> Bool {
        guard let colon = gameId.firstIndex(of: ":") else { return false }
        let shop = String(gameId[..<colon])
        let objectId = gameId[gameId.index(after: colon)...]
        return boardShops.contains(shop) && !objectId.allSatisfy(\.isWhitespace)
    }
}
