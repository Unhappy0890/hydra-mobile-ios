/// A direct message. `id` is the client nonce, the same from the moment it's sent; `seq` is its
/// place in the conversation, which only delivered messages have.
public struct ChatMessage: Sendable, Hashable {
    public var id: String
    public var seq: Int?
    public var fromMe: Bool
    /// Empty when `hidden`, or when the message is only images.
    public var text: String
    /// Epoch millis.
    public var createdAt: Int64
    public var status: Status
    public var replyToSeq: Int?
    /// What it replies to; nil for a plain message, or when the original is past retention.
    public var reply: ChatReply?
    /// At most one each: yours and your friend's.
    public var reactions: [ChatReaction]
    /// Removed by moderation: shown as a placeholder, with no actions but reporting.
    public var hidden: Bool
    /// In the order they were sent.
    public var images: [ChatImage]
    /// Share of the images uploaded, 0 to 1, while `Status.pending`.
    public var uploadProgress: Double
    /// Why a `Status.failed` message failed, when you can do something about it.
    public var failure: Failure?

    public init(
        id: String,
        seq: Int?,
        fromMe: Bool,
        text: String,
        createdAt: Int64,
        status: Status = .sent,
        replyToSeq: Int? = nil,
        reply: ChatReply? = nil,
        reactions: [ChatReaction] = [],
        hidden: Bool = false,
        images: [ChatImage] = [],
        uploadProgress: Double = 0,
        failure: Failure? = nil
    ) {
        self.id = id
        self.seq = seq
        self.fromMe = fromMe
        self.text = text
        self.createdAt = createdAt
        self.status = status
        self.replyToSeq = replyToSeq
        self.reply = reply
        self.reactions = reactions
        self.hidden = hidden
        self.images = images
        self.uploadProgress = uploadProgress
        self.failure = failure
    }

    /// `pending` is on its way (images uploading). The API holds a message with images while it
    /// checks them (`checking`), and turns it away when they break the rules (`blocked`).
    public enum Status: String, Sendable, CaseIterable { case sent, pending, checking, blocked, failed }

    public enum Failure: String, Sendable, CaseIterable { case dailyImageLimit }

    public var isReply: Bool { replyToSeq != nil }

    public var hasImages: Bool { !images.isEmpty }
}

public struct ChatReply: Sendable, Hashable {
    public var fromMe: Bool
    /// Empty when `hidden`, or when it's only images.
    public var text: String
    public var hidden: Bool
    public var imageCount: Int

    public init(fromMe: Bool, text: String, hidden: Bool = false, imageCount: Int = 0) {
        self.fromMe = fromMe
        self.text = text
        self.hidden = hidden
        self.imageCount = imageCount
    }
}

/// An image on a message.
public struct ChatImage: Sendable, Hashable {
    /// The API's attachment id, or a local one before the upload is reserved.
    public var id: String
    /// Where to load it from: a signed URL, or the prepared file for your own unsent images. Nil while removed.
    public var url: String?
    public var width: Int?
    public var height: Int?
    /// Blurred until tapped.
    public var spoiler: Bool

    public init(id: String, url: String?, width: Int?, height: Int?, spoiler: Bool) {
        self.id = id
        self.url = url
        self.width = width
        self.height = height
        self.spoiler = spoiler
    }
}

/// An image picked for the next message, already scaled down and stripped of metadata.
public struct ChatDraftImage: Sendable, Hashable {
    public var id: String
    /// The prepared copy on the device.
    public var path: String
    /// `image/jpeg` or `image/gif`.
    public var contentType: String
    public var width: Int
    public var height: Int
    public var bytes: Int64
    public var spoiler: Bool

    public init(
        id: String,
        path: String,
        contentType: String,
        width: Int,
        height: Int,
        bytes: Int64,
        spoiler: Bool = false
    ) {
        self.id = id
        self.path = path
        self.contentType = contentType
        self.width = width
        self.height = height
        self.bytes = bytes
        self.spoiler = spoiler
    }
}

/// Why picked images weren't all added, as desktop words it.
public enum ChatImageError: String, Sendable, CaseIterable {
    case tooMany, unsupported, gifTooLarge, tooLarge, unreadable
}

/// Images ready to add to the composer, and why any were left out.
public struct ChatImagePick: Sendable, Hashable {
    public var images: [ChatDraftImage]
    public var error: ChatImageError?

    public init(images: [ChatDraftImage], error: ChatImageError?) {
        self.images = images
        self.error = error
    }
}

public struct ChatReaction: Sendable, Hashable {
    public var emoji: String
    public var fromMe: Bool
    /// Yours, shown before the API has saved it.
    public var pending: Bool

    public init(emoji: String, fromMe: Bool, pending: Bool = false) {
        self.emoji = emoji
        self.fromMe = fromMe
        self.pending = pending
    }
}

/// One conversation as far as it's loaded, oldest message first.
public struct ChatThread: Sendable, Hashable {
    public var friendId: String
    public var messages: [ChatMessage]
    public var load: Load
    public var hasMoreBefore: Bool
    public var loadingOlder: Bool
    /// False once you're no longer friends; the history stays readable.
    public var canSend: Bool
    /// Where you had read up to when the conversation was opened, for the "New messages" line.
    public var lastReadSeq: Int

    public init(
        friendId: String,
        messages: [ChatMessage] = [],
        load: Load = .idle,
        hasMoreBefore: Bool = false,
        loadingOlder: Bool = false,
        canSend: Bool = true,
        lastReadSeq: Int = 0
    ) {
        self.friendId = friendId
        self.messages = messages
        self.load = load
        self.hasMoreBefore = hasMoreBefore
        self.loadingOlder = loadingOlder
        self.canSend = canSend
        self.lastReadSeq = lastReadSeq
    }

    public enum Load: String, Sendable, CaseIterable { case idle, loading, loaded, error }

    public var latestSeq: Int {
        messages.last(where: { $0.seq != nil })?.seq ?? 0
    }
}

/// A row in the Messages list.
public struct ChatConversation: Sendable, Hashable {
    public var friend: UserSummary
    /// The last message seen on this device; nil when only the unread count is known.
    public var lastMessage: ChatPreview?
    /// Epoch millis.
    public var lastMessageAt: Int64
    public var unreadCount: Int

    public init(friend: UserSummary, lastMessage: ChatPreview?, lastMessageAt: Int64, unreadCount: Int) {
        self.friend = friend
        self.lastMessage = lastMessage
        self.lastMessageAt = lastMessageAt
        self.unreadCount = unreadCount
    }
}

/// How far the Messages list has been fetched from the API since sign-in.
public struct ConversationPaging: Sendable, Hashable {
    /// The first page arrived at least once.
    public var firstPageLoaded: Bool
    /// The first page never arrived, and the last try failed.
    public var firstPageFailed: Bool
    public var loadingOlder: Bool
    public var olderFailed: Bool
    public var hasOlder: Bool

    public init(
        firstPageLoaded: Bool = false,
        firstPageFailed: Bool = false,
        loadingOlder: Bool = false,
        olderFailed: Bool = false,
        hasOlder: Bool = false
    ) {
        self.firstPageLoaded = firstPageLoaded
        self.firstPageFailed = firstPageFailed
        self.loadingOlder = loadingOlder
        self.olderFailed = olderFailed
        self.hasOlder = hasOlder
    }
}

public struct ChatPreview: Sendable, Hashable {
    public var text: String
    public var fromMe: Bool
    public var imageCount: Int
    public var hidden: Bool

    public init(text: String, fromMe: Bool, imageCount: Int = 0, hidden: Bool = false) {
        self.text = text
        self.fromMe = fromMe
        self.imageCount = imageCount
        self.hidden = hidden
    }
}

public enum ChatSendResult: Sendable, Hashable {
    case sent
    /// Try again at `untilMillis`. Nothing was sent, or, when `kept`, it's in the conversation as "Not sent".
    case rateLimited(untilMillis: Int64, kept: Bool = false)
    /// Nothing was sent: you're no longer friends.
    case notFriends
    /// Kept in the conversation as "Not sent", to retry.
    case failed
}

public enum ChatReactResult: String, Sendable, CaseIterable { case saved, rateLimited, failed }

/// The reasons the API takes, in the order the report sheet lists them.
public enum ChatReportReason: String, Sendable, CaseIterable {
    case harassment = "harassment"
    case scam = "scam"
    case sexualContent = "sexual_content"
    case hate = "hate"
    case selfHarm = "self_harm"
    case personalInformation = "personal_information"
    case other = "other"

    public var value: String { rawValue }
}

public enum ChatReportResult: String, Sendable, CaseIterable { case sent, rateLimited, failed }
