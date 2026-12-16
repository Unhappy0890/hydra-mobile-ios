import Foundation
import HydraData
import HydraModel

/// A Recent row: the conversation, plus what the friends list says about the friend now.
/// Port of Android's `ConversationItem`.
struct RecentConversation: Equatable, Identifiable, Sendable {
    var conversation: ChatConversation
    /// Nil when they aren't (or are no longer) your friend.
    var presence: Presence?
    var typing: Bool

    var id: String { conversation.friend.id }
}

/// The "Hydra" conversation's last message and unread count. Android's `OfficialConversation`.
struct RecentOfficial: Equatable, Sendable {
    var last: ChatMessage
    var unreadCount: Int
}

/// The conversations the Recent section lists. Port of Android's `MessagesViewModel`.
@MainActor @Observable
final class FriendsRecentModel {
    /// Nil until the first list is ready, so the empty state doesn't flash.
    private(set) var conversations: [RecentConversation]?
    private(set) var official: RecentOfficial?
    private(set) var paging: ConversationPaging

    private let chat: any ChatRepository
    private let friends: any FriendsRepository
    private let officialChat: any OfficialChatRepository

    private var chatList: [ChatConversation]?
    private var presence: [String: Presence] = [:]
    private var typing: Set<String> = []
    private var officialThread: ChatThread?
    private var officialUnread = 0

    init(chat: any ChatRepository, friends: any FriendsRepository, officialChat: any OfficialChatRepository) {
        self.chat = chat
        self.friends = friends
        self.officialChat = officialChat
        paging = chat.currentConversationPaging
        #if DEBUG
        if let forced = FriendsDebug.paging { paging = forced }
        #endif
    }

    func start() async {
        let conversations = chat.conversations()
        let friends = friends.friends()
        let typing = chat.typing
        let officialThread = officialChat.thread
        let officialUnread = officialChat.unreadCount
        var pagingUpdates: AsyncStream<ConversationPaging>? = chat.conversationPaging
        #if DEBUG
        if FriendsDebug.paging != nil { pagingUpdates = nil }
        #endif
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await observe(conversations) { self.chatList = $0; self.rebuild() } }
            group.addTask {
                await observe(friends) { list in
                    self.presence = Dictionary(list.map { ($0.user.id, $0.presence) }, uniquingKeysWith: { _, last in last })
                    self.rebuild()
                }
            }
            group.addTask { await observe(typing) { self.typing = $0; self.rebuild() } }
            group.addTask { await observe(officialThread) { self.officialThread = $0; self.rebuildOfficial() } }
            group.addTask { await observe(officialUnread) { self.officialUnread = $0; self.rebuildOfficial() } }
            if let pagingUpdates { group.addTask { await observe(pagingUpdates) { self.paging = $0 } } }
        }
    }

    func loadMore() { chat.loadMoreConversations() }

    private func rebuild() {
        guard let chatList else { return }
        conversations = chatList.map {
            RecentConversation(conversation: $0, presence: presence[$0.friend.id], typing: typing.contains($0.friend.id))
        }
    }

    private func rebuildOfficial() {
        guard let officialThread else { return }
        official = officialThread.messages.last.map { RecentOfficial(last: $0, unreadCount: officialUnread) }
    }
}

/// Runs `apply` on the main actor for every value of `stream`, until it ends or is cancelled.
func observe<Value: Sendable>(_ stream: AsyncStream<Value>, _ apply: @MainActor @Sendable (Value) -> Void) async {
    for await value in stream { await apply(value) }
}
