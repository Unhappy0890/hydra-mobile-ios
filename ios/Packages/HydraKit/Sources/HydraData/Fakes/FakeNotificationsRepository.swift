import Foundation
import HydraModel

/// In-memory `NotificationsRepository`. `unreadCount` follows reads and deletes; every mutation
/// fires `changes()`.
public final class FakeNotificationsRepository: NotificationsRepository {
    private let inbox: ValueBroadcast<[HydraNotification]>
    private let unread: ValueBroadcast<Int>
    private let events = EventBroadcast<Void>()

    /// Seeded with `FakeData.notifications` and the gift from `gift-1` (see `FakeCloudRepository`), so
    /// the gift prompt shows by itself.
    private let faults: FakeFaults

    public init(notifications: [HydraNotification] = FakeData.notifications + [FakeData.giftNotification], faults: FakeFaults = .launch) {
        self.faults = faults
        inbox = ValueBroadcast(notifications)
        unread = ValueBroadcast(notifications.filter { !$0.isRead }.count)
    }

    public var unreadCount: AsyncStream<Int> { faults.stream(.notifications, unread.stream()) }
    public var currentUnreadCount: Int { unread.value }
    public func changes() -> AsyncStream<Void> { events.stream() }

    public func refreshCount() async throws { try await faults.check(.notifications); unread.send(inbox.value.filter { !$0.isRead }.count) }

    public func page(skip: Int, take: Int, unreadOnly: Bool) async throws -> NotificationPage {
        try await faults.check(.notifications)
        let list = unreadOnly ? inbox.value.filter { !$0.isRead } : inbox.value
        let page = list.page(skip: skip, take: take)
        return NotificationPage(notifications: page.items, total: list.count, nextSkip: page.nextSkip)
    }

    public func markRead(id: String) async throws -> Bool {
        try await faults.check(.notifications)
        guard let index = inbox.value.firstIndex(where: { $0.id == id }) else { return false }
        if !inbox.value[index].isRead {
            inbox.update { $0[index].isRead = true }
            unread.update { $0 = max($0 - 1, 0) }
            events.send(())
        }
        return true
    }

    public func markAllRead() async throws -> Bool {
        try await faults.check(.notifications)
        inbox.update { list in for index in list.indices { list[index].isRead = true } }
        unread.send(0)
        events.send(())
        return true
    }

    public func delete(id: String, wasUnread: Bool) async throws -> Bool {
        try await faults.check(.notifications)
        guard inbox.value.contains(where: { $0.id == id }) else { return false }
        inbox.update { $0.removeAll { $0.id == id } }
        if wasUnread { unread.update { $0 = max($0 - 1, 0) } }
        events.send(())
        return true
    }

    public func clearAll() async throws -> Bool {
        try await faults.check(.notifications)
        inbox.send([])
        unread.send(0)
        events.send(())
        return true
    }

    public func fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?) async throws -> HydraNotification {
        try await faults.check(.notifications)
        return HydraNotification(id: id, kind: .other(type: type), pictureUrl: pictureUrl, isRead: false, createdAt: FakeData.now)
    }
}
