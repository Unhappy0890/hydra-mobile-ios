import Foundation
import HydraModel

/// Recent catalogue searches, stored on the device.
/// Port of Android's `SearchHistoryRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol SearchHistoryRepository: Sendable {}
