import Foundation
import HydraModel

/// Notifications: list, read state, clearing, request actions.
/// Port of Android's `NotificationsRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol NotificationsRepository: Sendable {}
