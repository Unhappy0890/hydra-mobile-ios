import Foundation
import HydraModel

/// The notification inbox. Port of Android's `NotificationsRepository` in
/// core/data/.../repository/Repositories.kt.
public protocol NotificationsRepository: Sendable {
    /// Kotlin's `unreadCount: StateFlow`; replays the current value.
    var unreadCount: AsyncStream<Int> { get }
    var currentUnreadCount: Int { get }
    /// Fires when the inbox changed (Kotlin's `changes: Flow<Unit>`).
    func changes() -> AsyncStream<Void>
    func refreshCount() async throws
    /// `take` defaults to `NotificationsRepositoryConstants.notificationPageSize`, `unreadOnly` to false.
    func page(skip: Int, take: Int, unreadOnly: Bool) async throws -> NotificationPage
    func markRead(id: String) async throws -> Bool
    func markAllRead() async throws -> Bool
    func delete(id: String, wasUnread: Bool) async throws -> Bool
    func clearAll() async throws -> Bool
    func fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?) async throws -> HydraNotification
}

/// Kotlin's `NotificationsRepository.Companion`.
public enum NotificationsRepositoryConstants {
    public static let notificationPageSize = 20
}

public extension NotificationsRepository {
    func page(skip: Int) async throws -> NotificationPage {
        try await page(skip: skip, take: NotificationsRepositoryConstants.notificationPageSize, unreadOnly: false)
    }

    func page(skip: Int, take: Int) async throws -> NotificationPage {
        try await page(skip: skip, take: take, unreadOnly: false)
    }

    func page(skip: Int, unreadOnly: Bool) async throws -> NotificationPage {
        try await page(skip: skip, take: NotificationsRepositoryConstants.notificationPageSize, unreadOnly: unreadOnly)
    }
}
