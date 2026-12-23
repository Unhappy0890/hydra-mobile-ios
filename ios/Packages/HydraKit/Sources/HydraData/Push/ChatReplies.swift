import Foundation
import HydraModel
import HydraShared

public struct ShownPush: Sendable, Equatable {
    public let id: String
    public let data: [String: String]

    public init(id: String, data: [String: String]) {
        self.id = id
        self.data = data
    }
}

public protocol ChatReplyNotifications: Sendable {
    func shown() async -> [ShownPush]
    func remove(ids: [String]) async
    func showReplyFailed(_ text: String, to chat: ChatPush, id: String) async
}

public final class ChatReplies: Sendable {
    struct Limits: Sendable {
        var account: Duration = .seconds(2)
        var friend: Duration = .seconds(1)
        var reply: Duration = .seconds(22)
        var late: Duration = .seconds(4)
    }

    private let push: any PushRepository
    private let chats: any ChatRepository
    private let friends: any FriendsRepository
    private let notifications: any ChatReplyNotifications
    private let limits: Limits

    public convenience init(
        push: any PushRepository,
        chats: any ChatRepository,
        friends: any FriendsRepository,
        notifications: any ChatReplyNotifications
    ) {
        self.init(push: push, chats: chats, friends: friends, notifications: notifications, limits: Limits())
    }

    init(
        push: any PushRepository,
        chats: any ChatRepository,
        friends: any FriendsRepository,
        notifications: any ChatReplyNotifications,
        limits: Limits
    ) {
        self.push = push
        self.chats = chats
        self.friends = friends
        self.notifications = notifications
        self.limits = limits
    }

    public func send(_ typed: String, to shown: ShownPush) async {
        guard let chat = ChatPush(userInfo: shown.data) else { return }
        let deadline = ContinuousClock.now + limits.reply
        let conversation = await conversation(of: chat, actedOn: shown.id)
        let signedIn = await signedInUserId(within: limits.account)
        if let signedIn, signedIn != chat.recipientId {
            await notifications.remove(ids: conversation.ids)
            return
        }
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return }
        let delivery = Task { signedIn == nil ? false : await deliver(text, to: chat) }
        defer { delivery.cancel() }
        let sent = await result(by: deadline) { await delivery.value }
        let failureId = UUID().uuidString
        if sent != true {
            let current = await signedInUserId(within: limits.account)
            if current == nil || current == chat.recipientId {
                await notifications.showReplyFailed(text, to: chat, id: failureId)
            }
            guard sent == nil, await result(by: deadline + limits.late, of: { await delivery.value }) == true else { return }
        }
        await notifications.remove(ids: conversation.ids + [failureId])
        guard push.isCurrentUser(userId: chat.recipientId) else { return }
        await markRead(chat, seq: conversation.newestSeq, by: deadline + limits.late)
    }

    private func conversation(of chat: ChatPush, actedOn id: String) async -> (ids: [String], newestSeq: Int?) {
        let others = await notifications.shown().compactMap { shown -> (id: String, seq: Int?)? in
            guard shown.id != id, let other = ChatPush(userInfo: shown.data),
                  other.sender.id == chat.sender.id, other.recipientId == chat.recipientId else { return nil }
            return (shown.id, other.seq)
        }
        return ([id] + others.map(\.id), ([chat.seq] + others.map(\.seq)).compactMap(\.self).max())
    }

    private func deliver(_ text: String, to chat: ChatPush) async -> Bool {
        let friend = await friend(chat.sender)
        guard push.isCurrentUser(userId: chat.recipientId) else { return false }
        return (try? await chats.send(friend: friend, text: text, replyToSeq: nil)) == .sent
    }

    private func friend(_ sender: ChatSender) async -> UserSummary {
        let known = await result(by: .now + limits.friend) { [friends] () -> UserSummary? in
            for await list in friends.friends() {
                if let friend = list.first(where: { $0.user.id == sender.id }) { return friend.user }
            }
            return nil
        }
        return (known ?? nil) ?? UserSummary(
            id: sender.id,
            displayName: sender.name,
            avatarUrl: sender.avatarUrl,
            isCloudSubscriber: false
        )
    }

    private func markRead(_ chat: ChatPush, seq: Int?, by deadline: ContinuousClock.Instant) async {
        guard let seq else { return }
        _ = await result(by: deadline) { [chats] in
            try? await chats.markRead(friendId: chat.sender.id, seq: seq)
        }
    }

    private func signedInUserId(within limit: Duration) async -> String? {
        await result(by: .now + limit) { [push] in (try? await push.signedInUserId()) ?? nil } ?? nil
    }

    private func result<T: Sendable>(
        by deadline: ContinuousClock.Instant,
        of work: @escaping @Sendable () async -> T
    ) async -> T? {
        let (results, continuation) = AsyncStream<T?>.makeStream()
        let working = Task { continuation.yield(await work()) }
        let waiting = Task {
            try? await Task.sleep(until: deadline)
            continuation.yield(nil)
        }
        defer {
            working.cancel()
            waiting.cancel()
        }
        for await result in results { return result }
        return nil
    }
}
