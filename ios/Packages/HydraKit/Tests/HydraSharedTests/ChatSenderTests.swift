import Foundation
import Testing
import HydraShared

@Suite struct ChatSenderTests {
    private func chat(_ changes: [String: String?] = [:]) -> [AnyHashable: Any] {
        var userInfo: [String: Any] = [
            "aps": ["alert": ["title": "Nova", "body": "gg"], "sound": "default", "mutable-content": 1, "thread-id": "chat:k3j2h1g0"],
            "kind": "chat_message",
            "recipientId": "a1b2c3d4",
            "senderId": "k3j2h1g0",
            "senderDisplayName": "Nova Star",
            "seq": "42",
            "hasAttachments": "false",
            "attachmentCount": "0",
            "messageText": "gg",
            "title": "Nova",
            "body": "Sent you a message",
            "createdAt": "2026-12-22T19:00:00.000Z",
            "senderProfileImageUrl": "https://cdn.example/nova.webp",
        ]
        for (key, value) in changes { userInfo[key] = value }
        return userInfo
    }

    @Test func aChatMessageNamesItsSender() throws {
        let sender = try #require(ChatSender(userInfo: chat()))
        #expect(sender == ChatSender(id: "k3j2h1g0", name: "Nova", avatarUrl: "https://cdn.example/nova.webp"))
        #expect(sender.conversationId == "chat:k3j2h1g0")
    }

    @Test(arguments: ["notification", "official_message", "something_new"])
    func otherKindsAreLeftAlone(kind: String) {
        #expect(ChatSender(userInfo: chat(["kind": kind])) == nil)
    }

    @Test(arguments: ["kind", "senderId"])
    func aMessageWithoutItsKeysIsLeftAlone(key: String) {
        #expect(ChatSender(userInfo: chat([key: nil])) == nil)
    }

    @Test(arguments: [nil, "", " \n"])
    func theDisplayNameStandsInForAMissingTitle(title: String?) {
        #expect(ChatSender(userInfo: chat(["title": title]))?.name == "Nova Star")
        #expect(ChatSender(userInfo: chat(["title": title, "senderDisplayName": title])) == nil)
    }

    @Test(arguments: [nil, "", "  "])
    func aMissingPictureIsNoPicture(url: String?) throws {
        let sender = try #require(ChatSender(userInfo: chat(["senderProfileImageUrl": url])))
        #expect(sender.avatarUrl == nil)
    }
}
