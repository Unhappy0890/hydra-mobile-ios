import Foundation
import HydraModel

/// The read-only "Hydra" conversation. Port of Android's `OfficialChatRepository` in
/// core/data/.../repository/Repositories.kt.
public protocol OfficialChatRepository: Sendable {
    /// Kotlin's `thread: StateFlow`; replays the current thread.
    var thread: AsyncStream<ChatThread> { get }
    var currentThread: ChatThread { get }
    var unreadCount: AsyncStream<Int> { get }
    var currentUnreadCount: Int { get }
    func open() async throws
    func loadOlder() async throws
    func markRead()
    func setForeground(foreground: Bool)
}

/// Kotlin's `OfficialChatRepository.Companion`.
public enum OfficialChatRepositoryConstants {
    public static let senderId = "HYDRAOFC"
}
