public struct ChatSender: Sendable, Equatable {
    public let id: String
    public let name: String
    public let avatarUrl: String?

    public init(id: String, name: String, avatarUrl: String?) {
        self.id = id
        self.name = name
        self.avatarUrl = avatarUrl
    }

    public init?(userInfo: [AnyHashable: Any]) {
        let data = PushMessage.data(userInfo: userInfo)
        func text(_ key: String) -> String? {
            data[key].flatMap { $0.allSatisfy(\.isWhitespace) ? nil : $0 }
        }
        guard data[PushMessage.kind] == PushMessage.kindChatMessage,
              let id = data[PushMessage.senderId],
              let name = text(PushMessage.title) ?? text(PushMessage.senderDisplayName) else { return nil }
        self.init(id: id, name: name, avatarUrl: text(PushMessage.senderProfileImageUrl))
    }

    public var conversationId: String { Self.conversationId(friendId: id) }

    public static func conversationId(friendId: String) -> String { "chat:\(friendId)" }
}
