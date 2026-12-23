import UserNotifications
import HydraShared

extension UNNotificationCategory {
    static var chatMessage: UNNotificationCategory {
        let reply = String(localized: "Reply", bundle: #bundle)
        return UNNotificationCategory(
            identifier: ChatPush.category,
            actions: [
                UNTextInputNotificationAction(
                    identifier: ChatPush.replyAction,
                    title: reply,
                    options: .authenticationRequired,
                    textInputButtonTitle: String(localized: "Send", bundle: #bundle),
                    textInputPlaceholder: reply
                ),
            ],
            intentIdentifiers: []
        )
    }
}
