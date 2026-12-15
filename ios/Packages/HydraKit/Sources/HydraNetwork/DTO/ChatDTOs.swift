import Foundation

// Wire models for direct messages (`/profile/chats/…`) and the realtime socket that pushes them,
// as the desktop launcher speaks them. A conversation is addressed by the friend's id; messages are
// numbered by `seq` within it, from 1 with no gaps.

public struct ChatMessageDTO: Decodable, Sendable {
    public let seq: Int
    public let senderId: String
    public let body: String
    /// The sender's id for the message, echoed back so an optimistic copy can be matched.
    public let clientNonce: String
    /// ISO instant.
    public let createdAt: String
    public let replyToSeq: Int?
    /// Null when it isn't a reply, or when the replied-to message is past retention.
    public let replyTo: ChatReplyDTO?
    public let reactions: [ChatReactionDTO]?
    /// Moderation removed it: `body` is empty and the images have no url.
    public let hidden: Bool?
    /// Images, in the order they were sent.
    public let attachments: [ChatAttachmentDTO]?

    public init(
        seq: Int,
        senderId: String,
        body: String,
        clientNonce: String,
        createdAt: String,
        replyToSeq: Int? = nil,
        replyTo: ChatReplyDTO? = nil,
        reactions: [ChatReactionDTO]? = nil,
        hidden: Bool? = nil,
        attachments: [ChatAttachmentDTO]? = nil
    ) {
        self.seq = seq
        self.senderId = senderId
        self.body = body
        self.clientNonce = clientNonce
        self.createdAt = createdAt
        self.replyToSeq = replyToSeq
        self.replyTo = replyTo
        self.reactions = reactions
        self.hidden = hidden
        self.attachments = attachments
    }
}

public struct ChatReplyDTO: Decodable, Sendable {
    public let senderId: String
    /// Empty when `hidden`, or when it's only images.
    public let body: String
    public let hidden: Bool?
    public let attachmentCount: Int?

    public init(senderId: String, body: String, hidden: Bool? = nil, attachmentCount: Int? = nil) {
        self.senderId = senderId
        self.body = body
        self.hidden = hidden
        self.attachmentCount = attachmentCount
    }
}

/// An image on a message.
public struct ChatAttachmentDTO: Decodable, Sendable {
    public let id: String
    /// `image/jpeg`, `image/png` or `image/gif`.
    public let contentType: String
    /// Null until the API's image check has read the file.
    public let width: Int?
    public let height: Int?
    /// Blurred until clicked.
    public let spoiler: Bool?
    /// Signed, valid for at least 23 hours. Null while moderation hides the message.
    public let url: String?

    public init(
        id: String,
        contentType: String,
        width: Int? = nil,
        height: Int? = nil,
        spoiler: Bool? = nil,
        url: String? = nil
    ) {
        self.id = id
        self.contentType = contentType
        self.width = width
        self.height = height
        self.spoiler = spoiler
        self.url = url
    }
}

/// One of your messages with images that hasn't reached the friend: `checking` while the API checks
/// the images, `blocked` when they broke the rules, `failed` when the check couldn't run.
public struct ChatPendingMessageDTO: Decodable, Sendable {
    public let clientNonce: String
    public let status: String
    public let body: String?
    public let replyToSeq: Int?
    /// ISO instant.
    public let createdAt: String
    public let attachments: [ChatAttachmentDTO]?

    public init(
        clientNonce: String,
        status: String,
        body: String? = nil,
        replyToSeq: Int? = nil,
        createdAt: String,
        attachments: [ChatAttachmentDTO]? = nil
    ) {
        self.clientNonce = clientNonce
        self.status = status
        self.body = body
        self.replyToSeq = replyToSeq
        self.createdAt = createdAt
        self.attachments = attachments
    }
}

public struct ChatReactionDTO: Decodable, Sendable {
    public let userId: String
    /// Null only in socket events, where it means the reaction was removed.
    public let emoji: String?
    public let updatedAt: String?

    public init(userId: String, emoji: String? = nil, updatedAt: String? = nil) {
        self.userId = userId
        self.emoji = emoji
        self.updatedAt = updatedAt
    }
}

/// One page of a conversation, oldest first. `hasMore` is about the direction paged in.
public struct ChatMessagesPageDTO: Decodable, Sendable {
    public let messages: [ChatMessageDTO]?
    public let hasMore: Bool?
    /// False once you're no longer friends; the history stays readable.
    public let canSend: Bool?
    public let lastReadSeq: Int?
    public let unreadCount: Int?
    /// Your messages with images not delivered yet, oldest first. Only on the latest page.
    public let pendingMessages: [ChatPendingMessageDTO]?

    public init(
        messages: [ChatMessageDTO]? = nil,
        hasMore: Bool? = nil,
        canSend: Bool? = nil,
        lastReadSeq: Int? = nil,
        unreadCount: Int? = nil,
        pendingMessages: [ChatPendingMessageDTO]? = nil
    ) {
        self.messages = messages
        self.hasMore = hasMore
        self.canSend = canSend
        self.lastReadSeq = lastReadSeq
        self.unreadCount = unreadCount
        self.pendingMessages = pendingMessages
    }
}

public struct SendChatMessageRequestDTO: Codable, Sendable {
    /// May be empty when `attachments` are set.
    public let body: String
    public let clientNonce: String
    public let replyToSeq: Int?
    public let attachments: [SendChatAttachmentDTO]?

    public init(
        body: String,
        clientNonce: String,
        replyToSeq: Int? = nil,
        attachments: [SendChatAttachmentDTO]? = nil
    ) {
        self.body = body
        self.clientNonce = clientNonce
        self.replyToSeq = replyToSeq
        self.attachments = attachments
    }
}

public struct SendChatAttachmentDTO: Codable, Sendable {
    public let id: String
    public let spoiler: Bool

    public init(id: String, spoiler: Bool = false) {
        self.id = id
        self.spoiler = spoiler
    }
}

/// Reserves one upload of exactly `size` bytes.
public struct ChatAttachmentRequestDTO: Codable, Sendable {
    public let contentType: String
    public let size: Int64

    public init(contentType: String, size: Int64) {
        self.contentType = contentType
        self.size = size
    }
}

/// `uploadUrl` takes one `PUT` of the file, for five minutes.
public struct ChatAttachmentReservationDTO: Decodable, Sendable {
    public let id: String
    public let uploadUrl: String
    public let expiresAt: String?

    public init(id: String, uploadUrl: String, expiresAt: String? = nil) {
        self.id = id
        self.uploadUrl = uploadUrl
        self.expiresAt = expiresAt
    }
}

public struct ChatReportRequestDTO: Codable, Sendable {
    /// `harassment`, `scam`, `sexual_content`, `hate`, `self_harm`, `personal_information` or `other`.
    public let reason: String
    /// Left out when blank: the API refuses an empty one.
    public let description: String?

    public init(reason: String, description: String? = nil) {
        self.reason = reason
        self.description = description
    }
}

public struct ChatReactionRequestDTO: Codable, Sendable {
    public let emoji: String

    public init(emoji: String) {
        self.emoji = emoji
    }
}

public struct ChatReactionsDTO: Decodable, Sendable {
    public let seq: Int
    public let reactions: [ChatReactionDTO]?

    public init(seq: Int, reactions: [ChatReactionDTO]? = nil) {
        self.seq = seq
        self.reactions = reactions
    }
}

public struct MarkChatReadRequestDTO: Codable, Sendable {
    public let seq: Int

    public init(seq: Int) {
        self.seq = seq
    }
}

public struct ChatUnreadCountDTO: Decodable, Sendable {
    public let unreadCount: Int?

    public init(unreadCount: Int? = nil) {
        self.unreadCount = unreadCount
    }
}

/// One page of every conversation, newest first. `nextCursor` is null on the last page.
public struct ChatConversationsPageDTO: Decodable, Sendable {
    public let conversations: [ChatConversationDTO]?
    public let nextCursor: String?

    public init(conversations: [ChatConversationDTO]? = nil, nextCursor: String? = nil) {
        self.conversations = conversations
        self.nextCursor = nextCursor
    }
}

public struct ChatConversationDTO: Decodable, Sendable {
    public let friendId: String
    /// Name and avatar, whatever the friend's profile visibility, and after an unfriend.
    public let friend: ChatFriendDTO
    public let lastMessage: ChatLastMessageDTO
    /// ISO instant.
    public let lastMessageAt: String
    public let lastReadSeq: Int?
    public let unreadCount: Int?
    public let canSend: Bool?

    public init(
        friendId: String,
        friend: ChatFriendDTO,
        lastMessage: ChatLastMessageDTO,
        lastMessageAt: String,
        lastReadSeq: Int? = nil,
        unreadCount: Int? = nil,
        canSend: Bool? = nil
    ) {
        self.friendId = friendId
        self.friend = friend
        self.lastMessage = lastMessage
        self.lastMessageAt = lastMessageAt
        self.lastReadSeq = lastReadSeq
        self.unreadCount = unreadCount
        self.canSend = canSend
    }
}

public struct ChatFriendDTO: Decodable, Sendable {
    public let id: String
    public let displayName: String
    public let profileImageUrl: String?

    public init(id: String, displayName: String, profileImageUrl: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.profileImageUrl = profileImageUrl
    }
}

public struct ChatLastMessageDTO: Decodable, Sendable {
    public let seq: Int
    public let senderId: String
    /// Empty when `hidden`, or when it's only images.
    public let body: String
    public let hidden: Bool?
    public let attachmentCount: Int?
    /// ISO instant.
    public let createdAt: String

    public init(
        seq: Int,
        senderId: String,
        body: String,
        hidden: Bool? = nil,
        attachmentCount: Int? = nil,
        createdAt: String
    ) {
        self.seq = seq
        self.senderId = senderId
        self.body = body
        self.hidden = hidden
        self.attachmentCount = attachmentCount
        self.createdAt = createdAt
    }
}

/// Conversations with unread messages, newest first.
public struct ChatUnreadSummaryDTO: Decodable, Sendable {
    public let totalUnread: Int?
    public let conversations: [ChatUnreadConversationDTO]?

    public init(totalUnread: Int? = nil, conversations: [ChatUnreadConversationDTO]? = nil) {
        self.totalUnread = totalUnread
        self.conversations = conversations
    }
}

public struct ChatUnreadConversationDTO: Decodable, Sendable {
    public let friendId: String
    public let unreadCount: Int
    /// ISO instant.
    public let lastMessageAt: String

    public init(friendId: String, unreadCount: Int, lastMessageAt: String) {
        self.friendId = friendId
        self.unreadCount = unreadCount
        self.lastMessageAt = lastMessageAt
    }
}

/// A short-lived token for the realtime socket at `url`, sent as its `Authorization: Bearer`.
public struct RealtimeTokenDTO: Decodable, Sendable {
    public let token: String
    public let url: String
    public let expiresIn: Int?

    public init(token: String, url: String, expiresIn: Int? = nil) {
        self.token = token
        self.url = url
        self.expiresIn = expiresIn
    }
}

/// Every realtime frame. `payload`'s shape depends on `event`.
public struct RealtimeEnvelopeDTO: Decodable, Sendable {
    public let v: Int?
    public let eventId: String
    public let event: String
    public let payload: JSONObject?
    public let publishedAt: String?

    public init(
        v: Int? = nil,
        eventId: String,
        event: String,
        payload: JSONObject? = nil,
        publishedAt: String? = nil
    ) {
        self.v = v
        self.eventId = eventId
        self.event = event
        self.payload = payload
        self.publishedAt = publishedAt
    }
}

/// `chatMessage`: sent to both sides, so your own messages come back too. No reactions on it.
public struct ChatMessageEventDTO: Decodable, Sendable {
    public let senderId: String
    public let recipientId: String
    public let seq: Int
    public let body: String
    public let clientNonce: String
    public let createdAt: String
    public let replyToSeq: Int?
    public let replyTo: ChatReplyDTO?
    public let attachments: [ChatAttachmentDTO]?

    public init(
        senderId: String,
        recipientId: String,
        seq: Int,
        body: String,
        clientNonce: String,
        createdAt: String,
        replyToSeq: Int? = nil,
        replyTo: ChatReplyDTO? = nil,
        attachments: [ChatAttachmentDTO]? = nil
    ) {
        self.senderId = senderId
        self.recipientId = recipientId
        self.seq = seq
        self.body = body
        self.clientNonce = clientNonce
        self.createdAt = createdAt
        self.replyToSeq = replyToSeq
        self.replyTo = replyTo
        self.attachments = attachments
    }
}

/// `chatReaction`: `senderId` reacted, or took it back when `emoji` is null.
public struct ChatReactionEventDTO: Decodable, Sendable {
    public let senderId: String
    public let recipientId: String
    public let seq: Int
    public let emoji: String?
    public let updatedAt: String?

    public init(
        senderId: String,
        recipientId: String,
        seq: Int,
        emoji: String? = nil,
        updatedAt: String? = nil
    ) {
        self.senderId = senderId
        self.recipientId = recipientId
        self.seq = seq
        self.emoji = emoji
        self.updatedAt = updatedAt
    }
}

public struct FriendPresenceEventDTO: Decodable, Sendable {
    public let friendId: String
    public let isOnline: Bool

    public init(friendId: String, isOnline: Bool) {
        self.friendId = friendId
        self.isOnline = isOnline
    }
}

/// `chatTyping`: only the friend gets it, at most every 3 seconds.
public struct ChatTypingEventDTO: Decodable, Sendable {
    public let senderId: String

    public init(senderId: String) {
        self.senderId = senderId
    }
}

/// `chatMessageHidden` and `chatMessageRestored`: moderation removed message `seq`, or put it back.
public struct ChatMessageVisibilityEventDTO: Decodable, Sendable {
    public let senderId: String
    public let recipientId: String
    public let seq: Int

    public init(senderId: String, recipientId: String, seq: Int) {
        self.senderId = senderId
        self.recipientId = recipientId
        self.seq = seq
    }
}

/// `chatMessageRejected`: only you get it, about your message with images. `reason` is `blocked` or `failed`.
public struct ChatMessageRejectedEventDTO: Decodable, Sendable {
    public let senderId: String
    public let recipientId: String
    public let clientNonce: String
    public let reason: String

    public init(senderId: String, recipientId: String, clientNonce: String, reason: String) {
        self.senderId = senderId
        self.recipientId = recipientId
        self.clientNonce = clientNonce
        self.reason = reason
    }
}

public struct OfficialMarkReadRequestDTO: Codable, Sendable {
    public let upToSeq: Int

    public init(upToSeq: Int) {
        self.upToSeq = upToSeq
    }
}

public struct OfficialMessagesDTO: Decodable, Sendable {
    public let messages: [OfficialMessageDTO]?
    public let unreadCount: Int?
    public let hasMoreBefore: Bool?
    public let nextPollSeconds: Int?

    public init(
        messages: [OfficialMessageDTO]? = nil,
        unreadCount: Int? = nil,
        hasMoreBefore: Bool? = nil,
        nextPollSeconds: Int? = nil
    ) {
        self.messages = messages
        self.unreadCount = unreadCount
        self.hasMoreBefore = hasMoreBefore
        self.nextPollSeconds = nextPollSeconds
    }
}

public struct OfficialMessageDTO: Decodable, Sendable {
    public let id: String
    public let seq: Int
    public let body: String?
    public let attachments: [ChatAttachmentDTO]?
    public let createdAt: String
    public let isUnread: Bool?

    public init(
        id: String,
        seq: Int,
        body: String? = nil,
        attachments: [ChatAttachmentDTO]? = nil,
        createdAt: String,
        isUnread: Bool? = nil
    ) {
        self.id = id
        self.seq = seq
        self.body = body
        self.attachments = attachments
        self.createdAt = createdAt
        self.isUnread = isUnread
    }
}
