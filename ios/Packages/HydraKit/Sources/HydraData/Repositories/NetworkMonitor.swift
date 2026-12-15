import Foundation
import HydraModel

/// Online/offline state of the device.
/// Port of Android's `NetworkMonitor` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol NetworkMonitor: Sendable {}
