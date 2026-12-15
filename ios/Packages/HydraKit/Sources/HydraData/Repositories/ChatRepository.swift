import Foundation
import HydraModel

/// Direct messages over the realtime WebSocket: threads, sending, reactions, images.
/// Port of Android's `ChatRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol ChatRepository: Sendable {}
