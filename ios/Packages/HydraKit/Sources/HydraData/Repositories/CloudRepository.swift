import Foundation
import HydraModel

/// Hydra Cloud saves, snapshots, legacy backups, gifts.
/// Port of Android's `CloudRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol CloudRepository: Sendable {}
