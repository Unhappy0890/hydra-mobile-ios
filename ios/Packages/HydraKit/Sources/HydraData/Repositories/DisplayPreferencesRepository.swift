import Foundation
import HydraModel

/// Display preferences (mature content and similar), stored on the device.
/// Port of Android's `DisplayPreferencesRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol DisplayPreferencesRepository: Sendable {}
