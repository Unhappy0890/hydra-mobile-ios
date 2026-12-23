import Intents
import UserNotifications
import HydraData
import HydraShared

/// What the app decides about showing pushes. Android's `PushNotifier`.
///
/// On Android the app draws every notification from the push's data: its channel, its tag (one
/// notification per chat, notification or official message), and its text when the server sends
/// none. On iOS the system draws a remote notification from `aps.alert` without running the app,
/// so the server sends the finished text, `apns-collapse-id` for the tag and `thread-id` for
/// grouping (see the backend notes in the port report). What's left for the app:
/// - in the foreground nothing shows, as Android drops every push while Hydra is on screen;
/// - signing out clears what's already shown.
final class PushNotifier {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    /// Android's `HydraMessagingService.onMessageReceived`: `if (foreground.isForeground) return`.
    /// iOS only asks while Hydra is in the foreground, so the answer is always "don't show".
    func foregroundPresentation() -> UNNotificationPresentationOptions {
        []
    }

    func localPresentation() -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    func clearChatNotifications(friendId: String) async {
        let delivered = await center.deliveredNotifications().map { (id: $0.request.identifier, userInfo: $0.request.content.userInfo) }
        center.removeDeliveredNotifications(withIdentifiers: PushMessage.chatNotificationIDs(from: friendId, in: delivered))
    }

    func forgetChat(friendId: String) async {
        try? await INInteraction.delete(with: ChatSender.conversationId(friendId: friendId))
        await clearChatNotifications(friendId: friendId)
    }

    /// Removes every Hydra notification on screen. Android's `clearAll`.
    func clearAll() {
        center.removeAllDeliveredNotifications()
        INInteraction.deleteAll()
    }
}

extension PushNotifier: ChatReplyNotifications {
    func shown() async -> [ShownPush] {
        await center.deliveredNotifications().map {
            ShownPush(id: $0.request.identifier, data: PushMessage.data(userInfo: $0.request.content.userInfo))
        }
    }

    func remove(ids: [String]) async {
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func showReplyFailed(_ text: String, to chat: ChatPush) async {
        let content = UNMutableNotificationContent()
        content.title = chat.sender.name
        content.body = "\(text)\n\(String(localized: "Couldn't send", bundle: #bundle))"
        content.threadIdentifier = chat.sender.conversationId
        content.categoryIdentifier = ChatPush.category
        content.userInfo = chat.data
        try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
