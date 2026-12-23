import Synchronization
import UserNotifications

final class NotificationDelivery: @unchecked Sendable {
    let original: UNNotificationContent
    private let handler: (UNNotificationContent) -> Void
    private let finished = Mutex(false)

    init(original: UNNotificationContent, handler: @escaping (UNNotificationContent) -> Void) {
        self.original = original
        self.handler = handler
    }

    func finish(with updated: UNNotificationContent?) {
        let first = finished.withLock { finished in
            defer { finished = true }
            return !finished
        }
        if first { handler(updated ?? original) }
    }
}
