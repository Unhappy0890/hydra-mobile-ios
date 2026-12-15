import Foundation
import HydraModel

/// Friends, friend requests, blocking.
/// Port of Android's `FriendsRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol FriendsRepository: Sendable {}
