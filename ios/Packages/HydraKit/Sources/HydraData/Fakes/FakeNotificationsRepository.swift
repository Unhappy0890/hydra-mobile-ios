import Foundation
import HydraModel

/// In-memory `NotificationsRepository`. `unreadCount` follows reads and deletes; every mutation
/// fires `changes()`.
public final class FakeNotificationsRepository: NotificationsRepository {
    private let inbox: ValueBroadcast<[HydraNotification]>
    private let unread: ValueBroadcast<Int>
    private let events = EventBroadcast<Void>()

    public init(notifications: [HydraNotification] = FakeData.notifications) {
        inbox = ValueBroadcast(notifications)
        unread = ValueBroadcast(notifications.filter { !$0.isRead }.count)
    }

    public var unreadCount: AsyncStream<Int> { unread.stream() }
    public var currentUnreadCount: Int { unread.value }
    public func changes() -> AsyncStream<Void> { events.stream() }

    public func refreshCount() async throws { unread.send(inbox.value.filter { !$0.isRead }.count) }

    public func page(skip: Int, take: Int, unreadOnly: Bool) async throws -> NotificationPage {
        let list = unreadOnly ? inbox.value.filter { !$0.isRead } : inbox.value
        let page = list.page(skip: skip, take: take)
        return NotificationPage(notifications: page.items, total: list.count, nextSkip: page.nextSkip)
    }

    public func markRead(id: String) async throws -> Bool {
        guard let index = inbox.value.firstIndex(where: { $0.id == id }) else { return false }
        if !inbox.value[index].isRead {
            inbox.update { $0[index].isRead = true }
            unread.update { $0 = max($0 - 1, 0) }
            events.send(())
        }
        return true
    }

    public func markAllRead() async throws -> Bool {
        inbox.update { list in for index in list.indices { list[index].isRead = true } }
        unread.send(0)
        events.send(())
        return true
    }

    public func delete(id: String, wasUnread: Bool) async throws -> Bool {
        guard inbox.value.contains(where: { $0.id == id }) else { return false }
        inbox.update { $0.removeAll { $0.id == id } }
        if wasUnread { unread.update { $0 = max($0 - 1, 0) } }
        events.send(())
        return true
    }

    public func clearAll() async throws -> Bool {
        inbox.send([])
        unread.send(0)
        events.send(())
        return true
    }

    public func fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?) async throws -> HydraNotification {
        HydraNotification(id: id, kind: .other(type: type), pictureUrl: pictureUrl, isRead: false, createdAt: FakeData.now)
    }
}
