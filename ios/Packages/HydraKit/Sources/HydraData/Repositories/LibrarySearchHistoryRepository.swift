import Foundation
import HydraModel

/// Recent library searches, stored on the device.
/// Port of Android's `LibrarySearchHistoryRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol LibrarySearchHistoryRepository: Sendable {}
