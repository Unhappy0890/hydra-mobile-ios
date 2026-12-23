import Foundation
import Testing
import HydraShared

@Suite struct ClearChatNotificationsTests {
    private func chat(_ id: String, from senderId: String?) -> (id: String, userInfo: [AnyHashable: Any]) {
        var userInfo: [AnyHashable: Any] = [
            "aps": ["alert": ["title": "Nova", "body": "hi"], "sound": "default", "mutable-content": 1, "thread-id": "chat:nova"],
            "kind": "chat_message",
            "recipientId": "me",
        ]
        userInfo["senderId"] = senderId
        return (id, userInfo)
    }

    private let friendRequest: (id: String, userInfo: [AnyHashable: Any]) = ("request", [
        "aps": ["alert": ["title": "New friend request", "body": "Nova"], "thread-id": "notification:n1"],
        "kind": "notification",
        "recipientId": "me",
        "notificationId": "n1",
        "type": "FRIEND_REQUEST_RECEIVED",
        "senderId": "nova",
        "variables": "{\"senderId\":\"nova\"}",
    ])

    @Test func severalMessagesFromAFriendAllGo() {
        let delivered = [chat("1", from: "nova"), chat("2", from: "nova"), chat("3", from: "nova")]
        #expect(PushMessage.chatNotificationIDs(from: "nova", in: delivered) == ["1", "2", "3"])
    }

    @Test func anotherFriendsMessagesStay() {
        let delivered = [chat("1", from: "nova"), chat("2", from: "pixel")]
        #expect(PushMessage.chatNotificationIDs(from: "nova", in: delivered) == ["1"])
    }

    @Test func aFriendRequestFromTheSamePersonStays() {
        #expect(PushMessage.chatNotificationIDs(from: "nova", in: [chat("1", from: "nova"), friendRequest]) == ["1"])
    }

    @Test func aMessageWithoutASenderStays() {
        #expect(PushMessage.chatNotificationIDs(from: "nova", in: [chat("1", from: nil)]).isEmpty)
    }

    @Test func nothingDeliveredClearsNothing() {
        #expect(PushMessage.chatNotificationIDs(from: "nova", in: []).isEmpty)
    }
}
