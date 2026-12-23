import Foundation
import Testing
import HydraShared

@Suite struct ChatPushTests {
    private func chat(_ changes: [String: Any?] = [:]) -> [AnyHashable: Any] {
        var userInfo: [String: Any] = [
            "aps": ["alert": ["title": "Nova", "body": "gg"], "mutable-content": 1, "thread-id": "chat:nova"],
            "kind": "chat_message",
            "recipientId": "me",
            "senderId": "nova",
            "senderDisplayName": "Nova",
            "seq": "42",
        ]
        for (key, value) in changes { userInfo[key] = value }
        return userInfo
    }

    @Test func aChatMessageCanBeAnswered() throws {
        let push = try #require(ChatPush(userInfo: chat()))
        #expect(push.sender.id == "nova")
        #expect(push.recipientId == "me")
        #expect(push.seq == 42)
    }

    @Test(arguments: ["notification", "official_message", "something_new"])
    func otherKindsCannot(kind: String) {
        #expect(ChatPush(userInfo: chat(["kind": kind])) == nil)
    }

    @Test(arguments: ["recipientId", "senderId"])
    func aMessageWithoutBothPeopleCannot(missing: String) {
        #expect(ChatPush(userInfo: chat([missing: nil])) == nil)
    }

    @Test(arguments: [("42", 42), ("0", nil), ("-1", nil), ("x", nil), (nil, nil)] as [(String?, Int?)])
    func onlyAPositiveSeqCounts(seq: String?, expected: Int?) throws {
        #expect(try #require(ChatPush(userInfo: chat(["seq": seq]))).seq == expected)
    }

    @Test func whatIsReadFromAPushReadsTheSameAgain() throws {
        let push = try #require(ChatPush(userInfo: chat()))
        #expect(ChatPush(userInfo: push.data) == push)
    }
}
