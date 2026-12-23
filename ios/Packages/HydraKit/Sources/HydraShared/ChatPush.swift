public struct ChatPush: Sendable, Equatable {
    public static let category = "chat_message"
    public static let replyAction = "reply"

    public let sender: ChatSender
    public let recipientId: String
    public let seq: Int?
    public let data: [String: String]

    public init?(userInfo: [AnyHashable: Any]) {
        let data = PushMessage.data(userInfo: userInfo)
        guard let sender = ChatSender(userInfo: userInfo), let recipientId = data[PushMessage.recipientId] else { return nil }
        self.sender = sender
        self.recipientId = recipientId
        self.data = data
        seq = data[PushMessage.seq].flatMap { Int($0) }.flatMap { $0 > 0 ? $0 : nil }
    }
}
