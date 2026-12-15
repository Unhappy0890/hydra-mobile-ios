import Foundation
import HydraModel

/// The official Hydra chat channel.
/// Port of Android's `OfficialChatRepository` in core/data/.../repository/Repositories.kt. Requirements are added
/// as the data layer is ported; see ios/AGENTS.md for how Kotlin signatures map to Swift.
public protocol OfficialChatRepository: Sendable {}
