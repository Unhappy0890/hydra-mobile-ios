import Foundation
import HydraModel

/// Direct messages with friends (`/profile/chats`), kept live by the realtime socket while Hydra is
/// in the foreground. Empty, and actions do nothing, when signed out.
///
/// Port of Android's `ChatRepository` in core/data/.../repository/Repositories.kt.
public protocol ChatRepository: Sendable {
    /// Every conversation, newest first. Kotlin's `conversations: Flow`.
    func conversations() -> AsyncStream<[ChatConversation]>

    /// Ids of friends whose message just arrived. Kotlin's `incomingMessages: Flow`.
    func incomingMessages() -> AsyncStream<String>

    /// Where fetching `conversations` stands, for the list's loading and retry states.
    var conversationPaging: AsyncStream<ConversationPaging> { get }
    var currentConversationPaging: ConversationPaging { get }

    /// Fetches the next page of `conversations` from the API, or the first one when it never arrived.
    func loadMoreConversations()

    /// The API takes images right now (the `CHAT_IMAGES` feature).
    var imagesEnabled: AsyncStream<Bool> { get }
    var currentImagesEnabled: Bool { get }

    /// Unread messages across every conversation.
    var totalUnread: AsyncStream<Int> { get }
    var currentTotalUnread: Int { get }

    /// Friends typing to you right now.
    var typing: AsyncStream<Set<String>> { get }
    var currentTyping: Set<String> { get }

    /// Kotlin's `thread(friendId): StateFlow`; replays the current thread.
    func thread(friendId: String) -> AsyncStream<ChatThread>
    func currentThread(friendId: String) -> ChatThread

    /// Loads the latest messages, or catches up when some are loaded already.
    func open(friend: UserSummary) async throws

    func loadOlder(friendId: String) async throws

    /// Sends `text` and `images`; either may be empty. A message with images is held by the API while
    /// it checks them, and only reaches the friend once they pass. `images` defaults to `[]`.
    func send(friend: UserSummary, text: String, replyToSeq: Int?, images: [ChatDraftImage]) async throws -> ChatSendResult

    /// Sends a "Not sent" message again, as the same message.
    func retry(friendId: String, messageId: String) async throws -> ChatSendResult

    /// Drops one of your messages with images that wasn't sent. False when the API still holds it.
    func dismiss(friendId: String, messageId: String) async throws -> Bool

    /// Prepares picked images (file URLs or URIs as strings) for a composer already holding `held`.
    func prepareImages(uris: [String], held: [ChatDraftImage]) async throws -> ChatImagePick

    /// Deletes the prepared copies of images taken out of the composer.
    func discardImages(images: [ChatDraftImage])

    /// Reports the friend's message `seq` to moderators, with up to 500 characters of `details`.
    func report(friendId: String, seq: Int, reason: ChatReportReason, details: String) async throws -> ChatReportResult

    /// Sets your one reaction on message `seq`, or takes it back when `emoji` is nil.
    func react(friendId: String, seq: Int, emoji: String?) async throws -> ChatReactResult

    /// Marks the loaded messages read, a moment after the last call.
    func markRead(friendId: String)

    func markRead(friendId: String, seq: Int) async throws -> Bool

    /// Tells the friend you're typing, at most every 3 seconds.
    func notifyTyping(friendId: String)

    /// The conversation on screen, whose arriving messages count as read; nil when none is.
    func setVisibleConversation(friendId: String?)

    /// Hydra is on screen; the realtime socket is only open while it is.
    func setForeground(foreground: Bool)

    /// Sites whose links from friends open without the "You're leaving Hydra" check.
    var trustedLinkHosts: AsyncStream<Set<String>> { get }
    var currentTrustedLinkHosts: Set<String> { get }

    func trustLinkHost(host: String)
}

public extension ChatRepository {
    func send(friend: UserSummary, text: String, replyToSeq: Int?) async throws -> ChatSendResult {
        try await send(friend: friend, text: text, replyToSeq: replyToSeq, images: [])
    }
}
