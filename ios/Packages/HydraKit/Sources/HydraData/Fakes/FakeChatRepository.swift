import Foundation
import HydraModel

/// In-memory `ChatRepository`. Sending appends to the thread and the conversation list; opening or
/// marking read clears the unread count. There's no socket, so nothing arrives on its own: call
/// `receive(_:from:)` to simulate an incoming message.
public final class FakeChatRepository: ChatRepository {
    private let threads: ValueBroadcast<[String: ChatThread]>
    private let conversationList: ValueBroadcast<[ChatConversation]>
    private let paging = ValueBroadcast(ConversationPaging(firstPageLoaded: true))
    private let imageSwitch: ValueBroadcast<Bool>
    private let unread: ValueBroadcast<Int>
    private let typingNow = ValueBroadcast<Set<String>>([])
    private let trusted = ValueBroadcast<Set<String>>([])
    private let incoming = EventBroadcast<String>()
    private let visible = ValueBroadcast<String?>(nil)

    private let faults: FakeFaults

    public init(
        friends: [UserSummary] = [FakeData.ana, FakeData.bruno],
        threads: [String: [ChatMessage]] = [FakeData.ana.id: FakeData.anaMessages],
        unread: [String: Int] = [FakeData.bruno.id: 2],
        imagesEnabled: Bool = true,
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        var byFriend: [String: ChatThread] = [:]
        var conversations: [ChatConversation] = []
        for friend in friends {
            let messages = threads[friend.id] ?? []
            byFriend[friend.id] = ChatThread(friendId: friend.id, messages: messages, load: messages.isEmpty ? .idle : .loaded)
            let last = messages.last
            conversations.append(ChatConversation(
                friend: friend,
                lastMessage: last.map { ChatPreview(text: $0.text, fromMe: $0.fromMe) },
                lastMessageAt: last?.createdAt ?? 0,
                unreadCount: unread[friend.id] ?? 0
            ))
        }
        self.threads = ValueBroadcast(byFriend)
        conversationList = ValueBroadcast(conversations.sorted { $0.lastMessageAt > $1.lastMessageAt })
        imageSwitch = ValueBroadcast(imagesEnabled)
        self.unread = ValueBroadcast(unread.values.reduce(0, +))
    }

    /// Simulates a message from `friend` arriving.
    public func receive(_ text: String, from friend: UserSummary) {
        let seq = (threads.value[friend.id]?.latestSeq ?? 0) + 1
        let message = FakeData.message("m-\(UUID().uuidString.prefix(8))", seq: seq, fromMe: false, text, minutesAgo: 0)
        append(message, friend: friend, unreadDelta: visible.value == friend.id ? 0 : 1)
        incoming.send(friend.id)
    }

    public func conversations() -> AsyncStream<[ChatConversation]> { faults.stream(.chat, conversationList.stream()) }
    public func incomingMessages() -> AsyncStream<String> { incoming.stream() }

    public var conversationPaging: AsyncStream<ConversationPaging> { paging.stream() }
    public var currentConversationPaging: ConversationPaging { paging.value }

    public func loadMoreConversations() {}

    public var imagesEnabled: AsyncStream<Bool> { imageSwitch.stream() }
    public var currentImagesEnabled: Bool { imageSwitch.value }
    public var totalUnread: AsyncStream<Int> { unread.stream() }
    public var currentTotalUnread: Int { unread.value }
    public var typing: AsyncStream<Set<String>> { typingNow.stream() }
    public var currentTyping: Set<String> { typingNow.value }

    public func thread(friendId: String) -> AsyncStream<ChatThread> {
        faults.stream(.chat, threads.stream { $0[friendId] ?? ChatThread(friendId: friendId) })
    }

    public func currentThread(friendId: String) -> ChatThread {
        threads.value[friendId] ?? ChatThread(friendId: friendId)
    }

    public func open(friend: UserSummary) async throws {
        try await faults.check(.chat)
        threads.update { threads in
            var thread = threads[friend.id] ?? ChatThread(friendId: friend.id)
            thread.load = .loaded
            thread.lastReadSeq = thread.latestSeq
            threads[friend.id] = thread
        }
        clearUnread(friend.id)
    }

    public func loadOlder(friendId: String) async throws { try await faults.check(.chat) }

    public func send(friend: UserSummary, text: String, replyToSeq: Int?, images: [ChatDraftImage]) async throws -> ChatSendResult {
        try await faults.check(.chat)
        let seq = (threads.value[friend.id]?.latestSeq ?? 0) + 1
        let message = ChatMessage(
            id: "m-\(UUID().uuidString.prefix(8))", seq: seq, fromMe: true, text: text, createdAt: FakeData.now,
            replyToSeq: replyToSeq,
            images: images.map { ChatImage(id: $0.id, url: $0.path, width: $0.width, height: $0.height, spoiler: $0.spoiler) }
        )
        append(message, friend: friend, unreadDelta: 0)
        return .sent
    }

    public func retry(friendId: String, messageId: String) async throws -> ChatSendResult {
        try await faults.check(.chat)
        threads.update { threads in
            guard let index = threads[friendId]?.messages.firstIndex(where: { $0.id == messageId }) else { return }
            threads[friendId]?.messages[index].status = .sent
        }
        return .sent
    }

    public func dismiss(friendId: String, messageId: String) async throws -> Bool {
        try await faults.check(.chat)
        guard threads.value[friendId]?.messages.contains(where: { $0.id == messageId }) == true else { return false }
        threads.update { $0[friendId]?.messages.removeAll { $0.id == messageId } }
        return true
    }

    public func prepareImages(uris: [String], held: [ChatDraftImage]) async throws -> ChatImagePick {
        try await faults.check(.chat)
        let prepared = uris.enumerated().map { offset, uri in
            ChatDraftImage(id: "img-\(held.count + offset)", path: uri, contentType: "image/jpeg", width: 1200, height: 800, bytes: 250_000, spoiler: false)
        }
        // Only the newly added images, as the live repository returns.
        return ChatImagePick(images: prepared, error: nil)
    }

    public func discardImages(images: [ChatDraftImage]) {}

    public func report(friendId: String, seq: Int, reason: ChatReportReason, details: String) async throws -> ChatReportResult { try await faults.check(.chat); return .sent }

    public func react(friendId: String, seq: Int, emoji: String?) async throws -> ChatReactResult {
        try await faults.check(.chat)
        threads.update { threads in
            guard let index = threads[friendId]?.messages.firstIndex(where: { $0.seq == seq }) else { return }
            threads[friendId]?.messages[index].reactions.removeAll { $0.fromMe }
            if let emoji { threads[friendId]?.messages[index].reactions.append(ChatReaction(emoji: emoji, fromMe: true)) }
        }
        return .saved
    }

    public func markRead(friendId: String) {
        threads.update { threads in
            let latest = threads[friendId]?.latestSeq ?? 0
            threads[friendId]?.lastReadSeq = latest
        }
        clearUnread(friendId)
    }

    public func markRead(friendId: String, seq: Int) async throws -> Bool {
        try await faults.check(.chat)
        threads.update { threads in
            let latest = threads[friendId]?.lastReadSeq ?? 0
            threads[friendId]?.lastReadSeq = max(latest, seq)
        }
        let newer = threads.value[friendId]?.messages.filter { !$0.fromMe && ($0.seq ?? 0) > seq }.count ?? 0
        clearUnread(friendId, keeping: newer)
        return true
    }

    public func notifyTyping(friendId: String) {}

    public func setVisibleConversation(friendId: String?) { visible.send(friendId) }

    public func setForeground(foreground: Bool) {}

    public var trustedLinkHosts: AsyncStream<Set<String>> { trusted.stream() }
    public var currentTrustedLinkHosts: Set<String> { trusted.value }
    public func trustLinkHost(host: String) { trusted.update { _ = $0.insert(host) } }

    private func append(_ message: ChatMessage, friend: UserSummary, unreadDelta: Int) {
        threads.update { threads in
            var thread = threads[friend.id] ?? ChatThread(friendId: friend.id)
            thread.messages.append(message)
            threads[friend.id] = thread
        }
        conversationList.update { list in
            var conversation = list.first { $0.friend.id == friend.id }
                ?? ChatConversation(friend: friend, lastMessage: nil, lastMessageAt: 0, unreadCount: 0)
            conversation.lastMessage = ChatPreview(text: message.text, fromMe: message.fromMe, imageCount: message.images.count)
            conversation.lastMessageAt = message.createdAt
            conversation.unreadCount += unreadDelta
            list.removeAll { $0.friend.id == friend.id }
            list.insert(conversation, at: 0)
        }
        if unreadDelta != 0 { unread.update { $0 += unreadDelta } }
    }

    private func clearUnread(_ friendId: String, keeping kept: Int = 0) {
        let cleared = (conversationList.value.first { $0.friend.id == friendId }?.unreadCount ?? 0) - kept
        guard cleared > 0 else { return }
        conversationList.update { list in
            if let index = list.firstIndex(where: { $0.friend.id == friendId }) { list[index].unreadCount = kept }
        }
        unread.update { $0 = max($0 - cleared, 0) }
    }
}
