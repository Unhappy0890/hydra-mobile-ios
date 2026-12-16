import Foundation
import HydraModel
import HydraNetwork
import Synchronization

// Port of Android's `chat/ChatMessages.kt`: chat wire models to messages, how loaded messages
// merge, the send window and the API's error codes.

extension ChatMessageDTO {
    func toMessage(myId: String) -> ChatMessage {
        ChatMessage(
            id: clientNonce,
            seq: seq,
            fromMe: senderId == myId,
            text: body,
            createdAt: parseInstant(createdAt),
            replyToSeq: replyToSeq,
            reply: replyTo?.toReply(myId: myId),
            reactions: (reactions ?? []).toReactions(myId: myId),
            hidden: hidden ?? false,
            images: (attachments ?? []).map { $0.toImage() }
        )
    }
}

extension ChatMessageEventDTO {
    /// Socket messages carry no reactions; merge them with `keepReactions`.
    func toMessage(myId: String) -> ChatMessage {
        ChatMessage(
            id: clientNonce,
            seq: seq,
            fromMe: senderId == myId,
            text: body,
            createdAt: parseInstant(createdAt),
            replyToSeq: replyToSeq,
            reply: replyTo?.toReply(myId: myId),
            images: (attachments ?? []).map { $0.toImage() }
        )
    }
}

extension ChatPendingMessageDTO {
    /// One of your messages with images the API is holding: `ChatMessage.Status.checking` and on.
    func toMessage() -> ChatMessage {
        let status: ChatMessage.Status = switch status {
        case "checking": .checking
        case "blocked": .blocked
        default: .failed
        }
        return ChatMessage(
            id: clientNonce,
            seq: nil,
            fromMe: true,
            text: body ?? "",
            createdAt: parseInstant(createdAt),
            status: status,
            replyToSeq: replyToSeq,
            images: (attachments ?? []).map { $0.toImage() }
        )
    }
}

private extension ChatReplyDTO {
    func toReply(myId: String) -> ChatReply {
        ChatReply(fromMe: senderId == myId, text: body, hidden: hidden ?? false, imageCount: attachmentCount ?? 0)
    }
}

extension ChatAttachmentDTO {
    func toImage() -> ChatImage {
        ChatImage(id: id, url: url, width: width, height: height, spoiler: spoiler ?? false)
    }
}

extension Array where Element == ChatReactionDTO {
    func toReactions(myId: String) -> [ChatReaction] {
        compactMap { dto in dto.emoji.map { ChatReaction(emoji: $0, fromMe: dto.userId == myId) } }
    }
}

extension Array where Element == ChatMessage {
    /// Adds `incoming` to the loaded messages. The same id (the client nonce) is the same message,
    /// so a delivery replaces its optimistic copy and a repeat replaces the first. Delivered messages
    /// sort by seq, unsent ones after them in the order they were written. `keepReactions` keeps the
    /// reactions already known when the incoming copy can't carry any (socket events).
    func mergedWith(_ incoming: [ChatMessage], keepReactions: Bool = false) -> [ChatMessage] {
        if incoming.isEmpty { return self }
        // Kotlin's LinkedHashMap: a replaced id keeps the place it was first seen at.
        var order: [String] = []
        var byId: [String: ChatMessage] = [:]
        order.reserveCapacity(count + incoming.count)
        for message in self {
            if byId.updateValue(message, forKey: message.id) == nil { order.append(message.id) }
        }
        for message in incoming {
            let known = byId[message.id]
            var merged = message
            if let known, keepReactions { merged.reactions = known.reactions }
            // A held message's images may come without a URL; your copies on the device still show them.
            if let known, merged.seq == nil, merged.images.contains(where: { $0.url == nil }),
               known.images.count == merged.images.count {
                merged.images = zip(merged.images, known.images).map { image, local in
                    var image = image
                    image.url = image.url ?? local.url
                    return image
                }
            }
            if byId.updateValue(merged, forKey: message.id) == nil { order.append(message.id) }
        }
        let values = order.compactMap { byId[$0] }
        // `sortedBy` is stable: equal seqs keep their order.
        let delivered = values.enumerated()
            .filter { $0.element.seq != nil }
            .sorted { ($0.element.seq!, $0.offset) < ($1.element.seq!, $1.offset) }
            .map(\.element)
        let unsent = values.filter { $0.seq == nil }
        return delivered + unsent
    }

    /// Moderation removed message `seq`, or put it back as `restored`. Removing empties the text and
    /// the image URLs, and quotes of it say so too.
    func withHidden(seq: Int, restored: ChatMessage? = nil) -> [ChatMessage] {
        map { message in
            if message.seq == seq {
                if let restored { return restored }
                var hidden = message
                hidden.hidden = true
                hidden.text = ""
                hidden.images = message.images.map { image in
                    var image = image
                    image.url = nil
                    return image
                }
                return hidden
            }
            if message.replyToSeq == seq {
                var quoting = message
                quoting.reply = message.reply.map { reply in
                    var reply = reply
                    reply.hidden = restored == nil
                    reply.text = restored?.text ?? ""
                    reply.imageCount = restored?.images.count ?? reply.imageCount
                    return reply
                }
                return quoting
            }
            return message
        }
    }

    /// Sets one side's reaction on message `seq`; a nil `emoji` takes it back.
    func withReaction(seq: Int, fromMe: Bool, emoji: String?, pending: Bool = false) -> [ChatMessage] {
        map { message in
            guard message.seq == seq else { return message }
            var changed = message
            let others = message.reactions.filter { $0.fromMe != fromMe }
            changed.reactions = others + (emoji.map { [ChatReaction(emoji: $0, fromMe: fromMe, pending: pending)] } ?? [])
            return changed
        }
    }

    func withReactions(seq: Int, reactions: [ChatReaction]) -> [ChatMessage] {
        map { message in
            guard message.seq == seq else { return message }
            var changed = message
            changed.reactions = reactions
            return changed
        }
    }
}

/// The API's send limit, 20 messages per fixed 10-second window, counted here too so a burst stops
/// before it reaches the API (as on desktop).
final class SendWindow: Sendable {
    private static let limit = 20
    private static let windowMillis: Int64 = 10_000
    private static let minWaitMillis: Int64 = 1_000

    private struct State {
        var start: Int64 = 0
        var count = 0
    }

    private let now: @Sendable () -> Int64
    private let state = Mutex(State())

    init(now: @escaping @Sendable () -> Int64 = currentTimeMillis) {
        self.now = now
    }

    /// Nil when a message may go now (and counts it); otherwise when the window frees up.
    func tryAcquire() -> Int64? {
        state.withLock { state in
            let time = now()
            if time - state.start >= Self.windowMillis {
                state.start = time
                state.count = 0
            }
            if state.count >= Self.limit { return Self.blockedUntil(state, time) }
            state.count += 1
            return nil
        }
    }

    /// The API turned a message away: wait out the window.
    func rejected() -> Int64 {
        state.withLock { state in
            state.count = Self.limit
            return Self.blockedUntil(state, now())
        }
    }

    private static func blockedUntil(_ state: State, _ time: Int64) -> Int64 {
        max(state.start + windowMillis, time + minWaitMillis)
    }
}

/// The API's chat error codes. Kotlin's top-level `RATE_LIMITED`, `NOT_FRIENDS`, … constants.
enum ChatErrorCode {
    static let rateLimited = "chat/rate-limited"
    static let notFriends = "chat/not-friends"
    static let attachmentNotFound = "chat/attachment-not-found"
    static let attachmentsDailyLimit = "chat/attachments-daily-limit"
    static let attachmentsUnavailable = "chat/attachments-unavailable"
    static let pendingMessageNotFound = "chat/pending-message-not-found"
}

/// The API's error code (`chat/rate-limited`, …) from a failed call, when it sent one.
func chatErrorCode(_ error: (any Error)?) -> String? {
    guard case let .http(status, body, _)? = error as? APIError else { return nil }
    let text = String(decoding: body, as: UTF8.self)
    if let match = text.firstMatch(of: /chat\/[a-z-]+/) { return String(match.output) }
    return status == 429 ? ChatErrorCode.rateLimited : nil
}

/// `chatErrorCode` of a failed result; nil for a success.
func chatErrorCode<T>(_ result: Result<T, any Error>) -> String? {
    if case let .failure(error) = result { chatErrorCode(error) } else { nil }
}

/// A conversation in the Messages list, kept on the device so the list shows offline.
struct ChatIndexEntry: Codable, Sendable, Hashable {
    var friendId: String
    var displayName: String
    var avatarUrl: String?
    var isCloudSubscriber: Bool
    var text: String
    var fromMe: Bool
    var at: Int64
    var imageCount: Int
    var hidden: Bool

    init(
        friendId: String,
        displayName: String,
        avatarUrl: String? = nil,
        isCloudSubscriber: Bool = false,
        text: String,
        fromMe: Bool,
        at: Int64,
        imageCount: Int = 0,
        hidden: Bool = false
    ) {
        self.friendId = friendId
        self.displayName = displayName
        self.avatarUrl = avatarUrl
        self.isCloudSubscriber = isCloudSubscriber
        self.text = text
        self.fromMe = fromMe
        self.at = at
        self.imageCount = imageCount
        self.hidden = hidden
    }

    private enum CodingKeys: String, CodingKey {
        case friendId, displayName, avatarUrl, isCloudSubscriber, text, fromMe, at, imageCount, hidden
    }

    /// Kotlin's defaults apply to keys a saved copy leaves out.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        friendId = try container.decode(String.self, forKey: .friendId)
        displayName = try container.decode(String.self, forKey: .displayName)
        avatarUrl = try container.decodeIfPresent(String.self, forKey: .avatarUrl)
        isCloudSubscriber = try container.decodeIfPresent(Bool.self, forKey: .isCloudSubscriber) ?? false
        text = try container.decode(String.self, forKey: .text)
        fromMe = try container.decode(Bool.self, forKey: .fromMe)
        at = try container.decode(Int64.self, forKey: .at)
        imageCount = try container.decodeIfPresent(Int.self, forKey: .imageCount) ?? 0
        hidden = try container.decodeIfPresent(Bool.self, forKey: .hidden) ?? false
    }
}
