import Foundation
import HydraModel

/// In-memory `OfficialChatRepository` with a couple of announcements from Hydra.
public final class FakeOfficialChatRepository: OfficialChatRepository {
    private let state: ValueBroadcast<ChatThread>
    private let unread: ValueBroadcast<Int>

    private let faults: FakeFaults

    public init(
        messages: [ChatMessage] = [
            FakeData.message("o-1", seq: 1, fromMe: false, "Welcome to Hydra!", minutesAgo: 60 * 24 * 3),
            FakeData.message("o-2", seq: 2, fromMe: false, "Leaderboards are live. Go climb them.", minutesAgo: 60 * 5),
        ],
        unread: Int = 1,
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        state = ValueBroadcast(ChatThread(
            friendId: OfficialChatRepositoryConstants.senderId, messages: messages, load: .loaded, canSend: false
        ))
        self.unread = ValueBroadcast(unread)
    }

    public var thread: AsyncStream<ChatThread> { faults.stream(.officialChat, state.stream()) }
    public var currentThread: ChatThread { state.value }
    public var unreadCount: AsyncStream<Int> { unread.stream() }
    public var currentUnreadCount: Int { unread.value }

    public func open() async throws {
        try await faults.check(.officialChat)
        state.update { $0.load = .loaded }
        markRead()
    }

    public func loadOlder() async throws { try await faults.check(.officialChat) }

    public func markRead() {
        state.update { $0.lastReadSeq = $0.latestSeq }
        unread.send(0)
    }

    public func setForeground(foreground: Bool) {}
}
