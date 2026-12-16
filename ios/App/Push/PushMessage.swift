import Foundation

/// The keys of a Hydra push. Android's `PushMessage`, the FCM data keys; an APNs payload carries
/// the same keys at its top level, next to `aps`.
nonisolated enum PushMessage {
    static let kind = "kind"
    static let recipientId = "recipientId"
    static let kindNotification = "notification"
    static let kindChatMessage = "chat_message"
    static let kindOfficialMessage = "official_message"

    static let notificationId = "notificationId"
    static let type = "type"
    static let variables = "variables"
    static let url = "url"
    static let pictureUrl = "pictureUrl"

    static let senderId = "senderId"
    static let senderDisplayName = "senderDisplayName"
    static let hasAttachments = "hasAttachments"

    static let messageId = "messageId"
    static let title = "title"
    static let body = "body"
    static let preview = "preview"

    /// The kinds whose opens are counted (`push_open`).
    static let kinds = [kindChatMessage, kindOfficialMessage, kindNotification]

    /// The push's data as Android's `RemoteMessage.data` has it: every top-level key but `aps`, as
    /// strings. FCM data values are always strings; here numbers and booleans are written out
    /// (`true`), and an object or array (say `variables`) becomes its JSON text, as FCM would carry it.
    static func data(userInfo: [AnyHashable: Any]) -> [String: String] {
        var data: [String: String] = [:]
        for (key, value) in userInfo {
            guard let key = key as? String, key != "aps", let text = text(of: value) else { continue }
            data[key] = text
        }
        return data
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
