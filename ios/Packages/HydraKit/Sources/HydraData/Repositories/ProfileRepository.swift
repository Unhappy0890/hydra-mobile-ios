import Foundation
import HydraModel

/// Profiles (yours and others'), stats, recent games, reviews, souvenirs, editing.
/// Port of Android's `ProfileRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol ProfileRepository: Sendable {}
