import Foundation
import Testing
import HydraData
import HydraModel
import HydraUI
@testable import FriendsFeature

@MainActor
private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

/// A few turns of the main actor, for work that should *not* happen.
@MainActor
private func settle() async {
    for _ in 0..<10 { await Task.yield() }
    try? await Task.sleep(for: .milliseconds(20))
}

private let ana = FakeData.ana

private func message(_ seq: Int, mine: Bool = false) -> ChatMessage {
    ChatMessage(id: "m-\(seq)", seq: seq, fromMe: mine, text: "hi \(seq)", createdAt: 0)
}

@MainActor
private func makeModel(_ messages: [ChatMessage], lastReadSeq: Int) -> (ConversationViewModel, ScriptedChatRepository) {
    let thread = ChatThread(friendId: ana.id, messages: messages, load: .loaded, lastReadSeq: lastReadSeq)
    let chat = ScriptedChatRepository(thread: thread)
    let model = ConversationViewModel(friend: ana, chat: chat, friends: FakeFriendsRepository(friends: FakeData.friends), now: { 1_000 })
    return (model, chat)
}

/// Android's `ConversationScreen` effects, now in the view model: "New messages", the jump
/// button's count, scrolling back down, and when the thread is marked read.
@MainActor
@Suite struct ConversationReadStateTests {
    @Test func newMessagesSitsBeforeTheFirstUnreadFromYourFriend() async {
        let (model, chat) = makeModel([message(1), message(2, mine: true), message(3), message(4)], lastReadSeq: 1)
        #expect(model.dividerSeq == 3)

        // Placed once: reading the thread doesn't move it.
        let task = Task { await model.start() }
        defer { task.cancel() }
        model.onVisible(true)
        await eventually { chat.currentThread(friendId: ana.id).lastReadSeq == 4 }
        await settle()
        #expect(model.dividerSeq == 3)
    }

    @Test func friendMessagesWhileScrolledUpAreCountedOnTheJumpButton() async {
        let (model, chat) = makeModel([message(1), message(2)], lastReadSeq: 2)
        let task = Task { await model.start() }
        defer { task.cancel() }
        model.onVisible(true)
        model.listMoved(to: .far)
        #expect(model.dividerSeq == nil)

        chat.receive("one")
        await eventually { model.unseen == 1 }
        #expect(model.unseen == 1)
        #expect(model.dividerSeq == 3)
        chat.receive("two")
        await eventually { model.unseen == 2 }
        #expect(model.unseen == 2)
        // The line stays before the first of them.
        #expect(model.dividerSeq == 3)
        #expect(model.scrollToBottomRequests == 0)

        // Back at the bottom: seen.
        let reads = chat.records.markReadCount
        model.listMoved(to: .atBottom)
        #expect(model.unseen == 0)
        #expect(chat.records.markReadCount == reads + 1)
    }

    @Test func aFriendMessageNearTheBottomScrollsDownInstead() async {
        let (model, chat) = makeModel([message(1)], lastReadSeq: 1)
        let task = Task { await model.start() }
        defer { task.cancel() }
        model.listMoved(to: .near)

        chat.receive("hey")
        await eventually { model.scrollToBottomRequests == 1 }
        #expect(model.scrollToBottomRequests == 1)
        #expect(model.unseen == 0)
        #expect(model.dividerSeq == nil)
    }

    @Test func yourOwnMessageClearsTheLineAndGoesBackDown() async {
        let (model, chat) = makeModel([message(1), message(2)], lastReadSeq: 1)
        let task = Task { await model.start() }
        defer { task.cancel() }
        model.listMoved(to: .far)
        chat.receive("while away")
        await eventually { model.unseen == 1 }
        #expect(model.dividerSeq == 2)

        model.onDraftChange("on my way")
        model.send()
        await eventually { model.scrollToBottomRequests == 1 }
        #expect(model.dividerSeq == nil)
        #expect(model.unseen == 0)
    }

    @Test func whatWasThereWhenTheScreenOpenedIsntNew() async {
        let (model, chat) = makeModel([message(1), message(2)], lastReadSeq: 0)
        let task = Task { await model.start() }
        defer { task.cancel() }
        model.listMoved(to: .far)
        // A reaction changes the thread but brings no new message.
        chat.update { $0.messages[0].reactions = [ChatReaction(emoji: "🔥", fromMe: false)] }
        await eventually { !model.thread.messages[0].reactions.isEmpty }
        #expect(model.unseen == 0)
        #expect(model.scrollToBottomRequests == 0)
    }

    @Test func nothingIsMarkedReadWhileTheAppIsInTheBackground() async {
        let (model, chat) = makeModel([message(1)], lastReadSeq: 0)
        let task = Task { await model.start() }
        defer { task.cancel() }

        // At the bottom of a loaded thread, but not on screen yet.
        await settle()
        #expect(chat.records.markReadCount == 0)

        model.onVisible(true)
        #expect(chat.records.markReadCount == 1)

        chat.receive("seen")
        await eventually { chat.records.markReadCount == 2 }
        #expect(chat.records.markReadCount == 2)

        // Backgrounded (or covered): a message that comes in stays unread.
        model.onVisible(false)
        chat.receive("not seen")
        await eventually { model.thread.messages.count == 3 }
        await settle()
        #expect(chat.records.markReadCount == 2)
        #expect(chat.records.visible.last == .some(nil))

        // Back in front, at the bottom: now it's seen.
        model.onVisible(true)
        #expect(chat.records.markReadCount == 3)
    }

    @Test func scrolledUpNothingIsMarkedRead() async {
        let (model, chat) = makeModel([message(1)], lastReadSeq: 0)
        let task = Task { await model.start() }
        defer { task.cancel() }
        model.listMoved(to: .near)
        model.onVisible(true)
        chat.receive("later")
        await eventually { model.thread.messages.count == 2 }
        await settle()
        #expect(chat.records.markReadCount == 0)
    }

    /// The lost-toast bug: the screen's `.task` stops listening when a push covers it, and with a
    /// single shared stream every later event went nowhere.
    @Test func aScreenThatCameBackStillHearsWhatHappened() async {
        let (model, _) = makeModel([message(1)], lastReadSeq: 1)
        let first = Task { @MainActor in for await _ in model.events.stream() {} }
        await settle()
        first.cancel()
        await settle()

        model.undoFriendship()
        await eventually { model.events.hasPending }
        var iterator = model.events.stream().makeAsyncIterator()
        #expect(await iterator.next() == .friendAction(done: true))

        model.startReport(seq: 1)
        model.sendReport(reason: .scam, details: "")
        #expect(await iterator.next() == .reportSent)
    }
}

/// SwiftUI cancels the screen's `.task` when a profile is pushed over it or the image viewer
/// covers it, and starts it again on the way back. Android's view model loads once, in `init`.
@MainActor
@Suite struct ConversationComesBackTests {
    @Test func comingBackFollowsTheThreadWithoutLoadingItAgain() async {
        let (model, chat) = makeModel([message(1), message(2)], lastReadSeq: 2)
        var task = Task { await model.start() }
        await eventually { chat.records.opens == 1 }
        model.listMoved(to: .far)

        // Covered by a profile: the task ends.
        task.cancel()
        await settle()
        chat.receive("while you were away")

        // Back: the thread is followed again, the history isn't reloaded or reset.
        task = Task { await model.start() }
        defer { task.cancel() }
        await eventually { model.thread.messages.count == 3 }
        await settle()
        #expect(chat.records.opens == 1)
        #expect(model.thread.messages.map(\.seq) == [1, 2, 3])
        #expect(model.unseen == 1)
        #expect(model.dividerSeq == 3)
    }

    @Test func theHydraChatLoadsOnceToo() async {
        let repository = ScriptedOfficialChatRepository(thread: ChatThread(friendId: "HYDRAOFC", messages: ChatScenario.officialHistory(), load: .loaded))
        let model = OfficialChatViewModel(officialChat: repository)
        var task = Task { await model.start() }
        await eventually { repository.openCount == 1 }
        task.cancel()
        await settle()
        task = Task { await model.start() }
        defer { task.cancel() }
        await settle()
        #expect(repository.openCount == 1)
        #expect(model.thread.messages.count == 4)
    }
}

extension ConversationViewModel {
    func onVisible(_ visible: Bool) {
        onVisible(visible, clearChatNotifications: ClearChatNotificationsAction { _ in })
    }
}

@MainActor
@Suite struct ConversationClearsNotificationsTests {
    @MainActor private final class Cleared {
        var friendIds: [String] = []
        var action: ClearChatNotificationsAction { ClearChatNotificationsAction { self.friendIds.append($0) } }
    }

    @Test func becomingVisibleClearsBeforeMessagesLoadAndWhileScrolledUp() {
        let chat = ScriptedChatRepository(thread: ChatThread(friendId: ana.id, load: .loading))
        let model = ConversationViewModel(friend: ana, chat: chat, friends: FakeFriendsRepository(friends: FakeData.friends), now: { 1_000 })
        let cleared = Cleared()
        model.listMoved(to: .far)
        model.onVisible(true, clearChatNotifications: cleared.action)
        #expect(cleared.friendIds == [ana.id])
        #expect(chat.records.markReadCount == 0)
    }

    @Test func hiddenOrInTheBackgroundClearsNothingUntilItsBack() async {
        let (model, chat) = makeModel([message(1)], lastReadSeq: 1)
        let task = Task { await model.start() }
        defer { task.cancel() }
        let cleared = Cleared()
        model.onVisible(false, clearChatNotifications: cleared.action)
        chat.receive("not seen")
        await eventually { model.thread.messages.count == 2 }
        #expect(cleared.friendIds.isEmpty)

        model.onVisible(true, clearChatNotifications: cleared.action)
        #expect(cleared.friendIds == [ana.id])
        model.onVisible(false, clearChatNotifications: cleared.action)
        #expect(cleared.friendIds == [ana.id])
        model.onVisible(true, clearChatNotifications: cleared.action)
        #expect(cleared.friendIds == [ana.id, ana.id])
    }
}
