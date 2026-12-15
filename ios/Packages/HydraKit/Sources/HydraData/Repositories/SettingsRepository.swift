import Foundation
import HydraModel

/// Account settings: profile visibility, Hydra Cloud status, account updates.
/// Port of Android's `SettingsRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol SettingsRepository: Sendable {}
