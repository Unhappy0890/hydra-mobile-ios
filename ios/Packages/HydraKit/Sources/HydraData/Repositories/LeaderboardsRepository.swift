import Foundation
import HydraModel

/// Global and friends rankings, per-game boards, your stats, reports.
/// Port of Android's `LeaderboardsRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol LeaderboardsRepository: Sendable {}
