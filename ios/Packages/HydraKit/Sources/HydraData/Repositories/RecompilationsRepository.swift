import Foundation
import HydraModel

/// Recompilations of a game.
/// Port of Android's `RecompilationsRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol RecompilationsRepository: Sendable {}
