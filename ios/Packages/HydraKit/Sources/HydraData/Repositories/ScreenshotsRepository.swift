import Foundation
import HydraModel

/// Screenshots of a game and a user, viewing, exporting.
/// Port of Android's `ScreenshotsRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol ScreenshotsRepository: Sendable {}
