import Foundation

/// The keys of a Hydra push. Android's `PushMessage`, the FCM data keys; an APNs payload carries
/// the same keys at its top level, next to `aps`.
public enum PushMessage {
    public static let kind = "kind"
    public static let recipientId = "recipientId"
    public static let kindNotification = "notification"
    public static let kindChatMessage = "chat_message"
    public static let kindOfficialMessage = "official_message"

    public static let notificationId = "notificationId"
    public static let type = "type"
    public static let variables = "variables"
    public static let url = "url"
    public static let pictureUrl = "pictureUrl"

    public static let senderId = "senderId"
    public static let senderDisplayName = "senderDisplayName"
    public static let senderProfileImageUrl = "senderProfileImageUrl"
    public static let hasAttachments = "hasAttachments"
    public static let seq = "seq"

    public static let messageId = "messageId"
    public static let title = "title"
    public static let body = "body"
    public static let preview = "preview"

    /// The kinds whose opens are counted (`push_open`).
    public static let kinds = [kindChatMessage, kindOfficialMessage, kindNotification]

    /// The push's data as Android's `RemoteMessage.data` has it: every top-level key but `aps`, as
    /// strings. FCM data values are always strings; here numbers and booleans are written out
    /// (`true`), and an object or array (say `variables`) becomes its JSON text, as FCM would carry it.
    public static func data(userInfo: [AnyHashable: Any]) -> [String: String] {
        var data: [String: String] = [:]
        for (key, value) in userInfo {
            guard let key = key as? String, key != "aps", let text = text(of: value) else { continue }
            data[key] = text
        }
        return data
    }

    public static func chatNotificationIDs(
        from friendId: String,
        in delivered: [(id: String, userInfo: [AnyHashable: Any])]
    ) -> [String] {
        delivered.filter { notification in
            let payload = data(userInfo: notification.userInfo)
            return payload[kind] == kindChatMessage && payload[senderId] == friendId
        }.map(\.id)
    }

    private static func text(of value: Any) -> String? {
        switch value {
        case let string as String:
            return string
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return number.boolValue ? "true" : "false" }
            return number.stringValue
        case is NSNull:
            return nil
        default:
            guard JSONSerialization.isValidJSONObject(value),
                  let json = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else { return nil }
            return String(decoding: json, as: UTF8.self)
        }
    }
}
