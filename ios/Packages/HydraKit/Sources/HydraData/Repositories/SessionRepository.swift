import Foundation
import HydraModel

/// Sign-in state, the signed-in user, signing in and out.
/// Port of Android's `SessionRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol SessionRepository: Sendable {}
