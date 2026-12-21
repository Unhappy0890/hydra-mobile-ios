import Foundation
import Testing
import HydraData
import HydraModel
@testable import FriendsFeature

/// Waits for the view model's background work to land.
@MainActor
private func eventually(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

/// The next screen event, once one is waiting.
@MainActor
private func nextEvent(_ model: ConversationViewModel) async -> ConversationEvent? {
    await eventually { model.events.hasPending }
    guard model.events.hasPending else { return nil }
    var iterator = model.events.stream().makeAsyncIterator()
    return await iterator.next()
}

private let ana = FakeData.ana

private func thread(_ messages: [ChatMessage] = [], canSend: Bool = true) -> ChatThread {
    ChatThread(friendId: ana.id, messages: messages, load: .loaded, canSend: canSend)
}

private func friendMessage(_ seq: Int, reactions: [ChatReaction] = []) -> ChatMessage {
    ChatMessage(id: "m-\(seq)", seq: seq, fromMe: false, text: "hi \(seq)", createdAt: 0, reactions: reactions)
}

private func draftImage(_ id: String) -> ChatDraftImage {
    ChatDraftImage(id: id, path: "/tmp/\(id).jpg", contentType: "image/jpeg", width: 10, height: 10, bytes: 100)
}

final class ManualClock {
    private let start = ContinuousClock.now
    var elapsed: Duration = .zero
    var now: ContinuousClock.Instant { start + elapsed }
}

@MainActor
private func makeModel(
    _ thread: ChatThread = thread(),
    script: ScriptedChatRepository.Script = .init(),
    friends: [Friend] = FakeData.friends,
    now: @escaping @Sendable () -> Int64 = { 1_000 },
    cooldownClock: ManualClock = ManualClock()
) -> (ConversationViewModel, ScriptedChatRepository, FakeFriendsRepository) {
    let chat = ScriptedChatRepository(thread: thread, script: script)
    let friendsRepository = FakeFriendsRepository(friends: friends)
    let model = ConversationViewModel(
        friend: ana, chat: chat, friends: friendsRepository, now: now, hintDuration: .milliseconds(30)
    ) { [cooldownClock] in cooldownClock.now }
    return (model, chat, friendsRepository)
}

@MainActor
@Suite struct ConversationViewModelTests {
    @Test func startsFromTheThreadAsItIs() {
        let (model, _, _) = makeModel(thread([friendMessage(1)]))
        #expect(model.thread.messages.map(\.id) == ["m-1"])
        #expect(model.imagesEnabled)
    }

    @Test func followsTheThreadTypingAndTheFriend() async {
        let (model, chat, _) = makeModel()
        let task = Task { await model.start() }
        defer { task.cancel() }
        await eventually { model.friendState != nil }
        #expect(model.friendState?.user.id == ana.id)

        chat.receive("hey")
        await eventually { model.thread.messages.count == 1 }
        #expect(model.thread.messages.map(\.text) == ["hey"])

        chat.setTyping(true)
        await eventually { model.typing }
        #expect(model.typing)
    }

    /// The route carries the name the previous screen had; the friends list's is newer.
    @Test func theFriendsListsNameAndAvatarWinOverTheRoutes() async {
        let renamed = UserSummary(id: ana.id, displayName: "Ana B.", avatarUrl: "https://example.com/new.png", isCloudSubscriber: true)
        let (model, _, _) = makeModel(friends: [Friend(user: renamed, presence: .online, currentGame: nil)])
        #expect(model.shownFriend == ana)

        let task = Task { await model.start() }
        defer { task.cancel() }
        await eventually { model.friendState != nil }
        #expect(model.shownFriend == renamed)
        #expect(model.friend == ana)
    }

    @Test func sendingClearsTheComposerAndSendsTheTrimmedText() async {
        let (model, chat, _) = makeModel(thread([friendMessage(1)]))
        model.replyTo(seq: 1)
        model.onDraftChange("  see you  ")
        model.send()

        #expect(model.draft.isEmpty)
        #expect(model.replyToSeq == nil)
        await eventually { !chat.records.sent.isEmpty }
        #expect(chat.records.sent.map(\.text) == ["see you"])
        #expect(chat.records.sent.map(\.replyToSeq) == [1])
    }

    @Test func nothingToSendSendsNothing() async {
        let (model, chat, _) = makeModel()
        model.onDraftChange("   ")
        model.send()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(chat.records.sent.isEmpty)
        #expect(model.composerShakes == 0)
    }

    @Test func aMessageOverTheLimitShakesInstead() async {
        let (model, chat, _) = makeModel()
        model.onDraftChange(String(repeating: "a", count: messageMaxLength + 1))
        model.send()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(model.composerShakes == 1)
        #expect(chat.records.sent.isEmpty)
        #expect(model.draft.count == messageMaxLength + 1)
    }

    @Test func theLimitCountsUTF16LikeAndroid() async {
        let (model, chat, _) = makeModel()
        // 1,000 emoji are 2,000 UTF-16 units: right at the limit.
        model.onDraftChange(String(repeating: "🔥", count: 1_000))
        model.send()
        await eventually { !chat.records.sent.isEmpty }
        #expect(chat.records.sent.count == 1)
    }

    @Test func theRateLimitPutsTheMessageBackAndCoolsDown() async {
        var script = ScriptedChatRepository.Script()
        script.sendResult = .rateLimited(untilMillis: 9_000)
        let (model, _, _) = makeModel(thread([friendMessage(1)]), script: script)
        model.replyTo(seq: 1)
        model.onDraftChange("too fast")
        model.send()

        await eventually { model.cooldownUntil == 9_000 }
        #expect(model.draft == "too fast")
        #expect(model.replyToSeq == 1)
        #expect(model.composerShakes == 1)

        // Still cooling down: the next try shakes without sending.
        model.send()
        #expect(model.composerShakes == 2)
    }

    @Test func aRateLimitedMessageKeptAsNotSentStaysOutOfTheComposer() async {
        var script = ScriptedChatRepository.Script()
        script.sendResult = .rateLimited(untilMillis: 9_000, kept: true)
        let (model, chat, _) = makeModel(script: script)
        model.onDraftChange("kept")
        model.send()

        await eventually { model.cooldownUntil == 9_000 }
        #expect(model.draft.isEmpty)
        #expect(chat.currentThread(friendId: ana.id).messages.map(\.status) == [.failed])
    }

    @Test func notBeingFriendsPutsTheMessageBack() async {
        var script = ScriptedChatRepository.Script()
        script.sendResult = .notFriends
        let (model, chat, _) = makeModel(script: script)
        model.onDraftChange("hello?")
        model.send()

        await eventually { !chat.records.sent.isEmpty && !model.draft.isEmpty }
        #expect(model.draft == "hello?")
    }

    @Test func aThreadYouCantSendToSendsNothing() async {
        let (model, chat, _) = makeModel(thread(canSend: false))
        model.onDraftChange("hi")
        model.send()
        try? await Task.sleep(for: .milliseconds(20))
        #expect(chat.records.sent.isEmpty)
    }

    @Test func typingIsReportedOnlyForRealText() {
        let (model, chat, _) = makeModel()
        model.onDraftChange("  ")
        #expect(chat.records.typingNotified == 0)
        model.onDraftChange("h")
        #expect(chat.records.typingNotified == 1)
    }

    @Test func pickingYourReactionAgainTakesItBack() async {
        let clock = ManualClock()
        let (model, chat, _) = makeModel(thread([friendMessage(1, reactions: [ChatReaction(emoji: "🔥", fromMe: true)])]), cooldownClock: clock)
        let task = Task { await model.start() }
        defer { task.cancel() }

        model.react(seq: 1, emoji: "🔥")
        await eventually { chat.records.reactions.count == 1 }
        #expect(chat.records.reactions.first?.emoji == nil)

        await eventually { model.thread.messages.first?.reactions.isEmpty == true }
        clock.elapsed += .milliseconds(500)
        model.react(seq: 1, emoji: "👍")
        await eventually { chat.records.reactions.count == 2 }
        #expect(chat.records.reactions.last?.emoji == "👍")
    }

    @Test func aReactionInFlightIgnoresAnotherOnTheSameMessage() async {
        let (model, chat, _) = makeModel(thread([friendMessage(1)]))
        model.react(seq: 1, emoji: "🔥")
        model.react(seq: 1, emoji: "👍")
        await eventually { !chat.records.reactions.isEmpty }
        try? await Task.sleep(for: .milliseconds(20))
        #expect(chat.records.reactions.map(\.emoji) == ["🔥"])
    }

    @Test func aFailedReactionShowsAHintForAWhile() async {
        var script = ScriptedChatRepository.Script()
        script.reactResult = .rateLimited
        let (model, _, _) = makeModel(thread([friendMessage(1)]), script: script)
        model.react(seq: 1, emoji: "🔥")
        await eventually { model.reactionHint == .rateLimited }
        #expect(model.reactionHint == .rateLimited)
        await eventually { model.reactionHint == nil }
        #expect(model.reactionHint == nil)
    }

    @Test func recentEmojiPutTheLatestFirstAndKeepSixteen() {
        let (model, _, _) = makeModel()
        #expect(model.recentEmoji.count == 16)
        model.insertEmoji("🦆")
        #expect(model.recentEmoji.first == "🦆")
        #expect(model.recentEmoji.count == 16)
        #expect(model.draft == "🦆")

        model.insertEmoji("🔥")
        #expect(Array(model.recentEmoji.prefix(2)) == ["🔥", "🦆"])
        #expect(model.recentEmoji.filter { $0 == "🔥" }.count == 1)
        #expect(model.draft == "🦆🔥")
    }

    @Test func aReportThatGoesThroughClosesTheSheet() async {
        let (model, chat, _) = makeModel(thread([friendMessage(1)]))
        model.startReport(seq: 1)
        #expect(model.reportSeq == 1)
        model.sendReport(reason: .scam, details: "free skins")

        #expect(await nextEvent(model) == .reportSent)
        #expect(model.reportSeq == nil)
        #expect(chat.records.reports.map(\.reason) == [.scam])
        #expect(chat.records.reports.map(\.details) == ["free skins"])
    }

    @Test func aFailedReportStaysOpenWithItsError() async {
        var script = ScriptedChatRepository.Script()
        script.reportResult = .failed
        let (model, _, _) = makeModel(thread([friendMessage(1)]), script: script)
        model.startReport(seq: 1)
        model.sendReport(reason: .other, details: "")

        await eventually { model.reportError == .failed }
        #expect(model.reportSeq == 1)
        model.clearReportError()
        #expect(model.reportError == nil)
    }

    @Test func theReportLimitOnlyPassesWithTime() async {
        var script = ScriptedChatRepository.Script()
        script.reportResult = .rateLimited
        let (model, _, _) = makeModel(thread([friendMessage(1)]), script: script)
        model.startReport(seq: 1)
        model.sendReport(reason: .hate, details: "")

        await eventually { model.reportError == .rateLimited }
        model.clearReportError()
        #expect(model.reportError == .rateLimited)
    }

    @Test func aReportOnItsWayCantBeCancelled() async {
        var script = ScriptedChatRepository.Script()
        script.reportDelay = .milliseconds(100)
        let (model, _, _) = makeModel(thread([friendMessage(1)]), script: script)
        model.startReport(seq: 1)
        model.sendReport(reason: .harassment, details: "")
        #expect(model.reportSending)
        model.cancelReport()
        #expect(model.reportSeq == 1)

        await eventually { !model.reportSending }
        #expect(model.reportSeq == nil)
    }

    @Test func pickedImagesWaitInTheComposer() async {
        let (model, chat, _) = makeModel()
        var read = false
        model.addImages(uris: ["file:///tmp/a.png", "file:///tmp/b.png"]) { read = true }
        #expect(model.preparingImages)

        await eventually { !model.preparingImages }
        #expect(read)
        #expect(model.draftImages.map(\.path) == ["/tmp/a.png", "/tmp/b.png"])
        #expect(chat.records.prepared == [["file:///tmp/a.png", "file:///tmp/b.png"]])

        let first = model.draftImages[0].id
        model.toggleSpoiler(imageId: first)
        #expect(model.draftImages[0].spoiler)

        model.removeImage(imageId: first)
        #expect(model.draftImages.count == 1)
        #expect(chat.records.discarded.map(\.id) == [first])
    }

    @Test func imagesAloneCanBeSent() async {
        let (model, chat, _) = makeModel()
        model.addImages(uris: ["file:///tmp/a.png"])
        await eventually { !model.draftImages.isEmpty }
        model.send()

        #expect(model.draftImages.isEmpty)
        await eventually { !chat.records.sent.isEmpty }
        #expect(chat.records.sent.first?.text == "")
        #expect(chat.records.sent.first?.images.count == 1)
    }

    @Test func imagesThatDontFitShowWhyForAWhile() async {
        var script = ScriptedChatRepository.Script()
        script.prepare = { _, held in ChatImagePick(images: [], error: .tooMany) }
        let (model, _, _) = makeModel(script: script)
        model.addImages(uris: ["file:///tmp/a.png"])

        await eventually { model.imageError == .tooMany }
        #expect(model.imageError == .tooMany)
        await eventually { model.imageError == nil }
        #expect(model.imageError == nil)
    }

    /// Android's prepare says "Couldn't read that image" for a pick it can't open; here the
    /// picker's copy can fail first, and that has to say so too.
    @Test func picksThatCouldntBeReadSaySo() async {
        let (model, chat, _) = makeModel()
        model.addImages { PickedImages(files: [URL(filePath: "/tmp/a.png")], unreadable: 1) }

        await eventually { model.imageError == .unreadable }
        #expect(model.draftImages.map(\.path) == ["/tmp/a.png"])
        #expect(chat.records.prepared == [["file:///tmp/a.png"]])
    }

    @Test func noPickThatCouldBeReadStillSaysSo() async {
        let (model, chat, _) = makeModel()
        model.addImages { PickedImages(files: [], unreadable: 2) }

        await eventually { model.imageError == .unreadable }
        #expect(!model.preparingImages)
        #expect(chat.records.prepared.isEmpty)
    }

    @Test func theFirstReasonWinsOverAnUnreadablePick() async {
        var script = ScriptedChatRepository.Script()
        script.prepare = { _, _ in ChatImagePick(images: [], error: .tooLarge) }
        let (model, _, _) = makeModel(script: script)
        model.addImages { PickedImages(files: [URL(filePath: "/tmp/a.png")], unreadable: 1) }

        await eventually { model.imageError != nil }
        #expect(model.imageError == .tooLarge)
    }

    @Test func nothingPickedReleasesStraightAway() {
        let (model, chat, _) = makeModel()
        var read = false
        model.addImages(uris: []) { read = true }
        #expect(read)
        #expect(!model.preparingImages)
        #expect(chat.records.prepared.isEmpty)
    }

    @Test func aRateLimitedMessageThatComesBackKeepsItsImages() async {
        var script = ScriptedChatRepository.Script()
        script.sendResult = .rateLimited(untilMillis: 9_000)
        let (model, _, _) = makeModel(script: script)
        model.addImages(uris: ["file:///tmp/a.png"])
        await eventually { !model.draftImages.isEmpty }
        model.send()

        await eventually { model.cooldownUntil == 9_000 }
        #expect(model.draftImages.count == 1)
    }

    @Test func undoingTheFriendshipLeavesTheConversation() async {
        let (model, _, friends) = makeModel()
        model.undoFriendship()
        #expect(await nextEvent(model) == .friendAction(done: true))

        var gone = true
        for await list in friends.friends() {
            gone = !list.contains { $0.user.id == ana.id }
            break
        }
        #expect(gone)
    }

    @Test func aFriendActionThatFailsSaysSo() async {
        let (model, _, _) = makeModel(friends: [])
        model.blockFriend()
        #expect(await nextEvent(model) == .friendAction(done: false))
    }

    @Test func repliesAndReadStateGoToTheRepository() {
        let (model, chat, _) = makeModel(thread([friendMessage(1)]))
        model.replyTo(seq: 1)
        #expect(model.replyToSeq == 1)
        model.cancelReply()
        #expect(model.replyToSeq == nil)

        model.markRead()
        #expect(chat.records.markReadCount == 1)
        model.onVisible(true)
        model.onVisible(false)
        #expect(chat.records.visible == [ana.id, nil])

        model.trustHost("example.com")
        #expect(chat.currentTrustedLinkHosts == ["example.com"])
    }

    @Test func retryAndDismissReachTheRepository() async {
        var script = ScriptedChatRepository.Script()
        script.retryResult = .rateLimited(untilMillis: 7_000)
        let (model, chat, _) = makeModel(script: script)
        model.retry(messageId: "x")
        await eventually { model.cooldownUntil == 7_000 }
        #expect(chat.records.retried == ["x"])

        model.dismiss(messageId: "y")
        await eventually { !chat.records.dismissed.isEmpty }
        #expect(chat.records.dismissed == ["y"])
    }

    @Test func loadingOlderPrependsAPage() async {
        var script = ScriptedChatRepository.Script()
        script.olderPages = [[friendMessage(1)]]
        var older = thread([friendMessage(2)])
        older.hasMoreBefore = true
        let (model, _, _) = makeModel(older, script: script)
        let task = Task { await model.start() }
        defer { task.cancel() }

        model.loadOlder()
        await eventually { model.thread.messages.count == 2 }
        #expect(model.thread.messages.map(\.seq) == [1, 2])
        #expect(!model.thread.hasMoreBefore)
    }
}

@MainActor
@Suite struct ComposerTests {
    private func hint(
        canSend: Bool = true, coolingDown: Bool = false, imageError: ChatImageError? = nil,
        reactionHint: ReactionHint? = nil, tooLongBy: Int = 0, typing: Bool = false, offline: Bool = false
    ) -> ComposerHint? {
        composerHint(
            friendName: "Ana", canSend: canSend, coolingDown: coolingDown, imageError: imageError,
            reactionHint: reactionHint, tooLongBy: tooLongBy, typing: typing, offline: offline
        )
    }

    @Test func theHintFollowsAndroidsPriority() {
        let everything = hint(canSend: false, coolingDown: true, imageError: .tooMany, reactionHint: .failed, tooLongBy: 3, typing: true, offline: true)
        #expect(everything == ComposerHint(text: "You can only message friends. Your history with Ana stays here.", error: false))
        #expect(hint(coolingDown: true, imageError: .tooMany)?.text == "You're sending messages too fast. Wait a moment before sending more.")
        #expect(hint(imageError: .tooMany, reactionHint: .failed)?.text == "Up to 4 images per message.")
        #expect(hint(reactionHint: .rateLimited, tooLongBy: 2)?.text == "You're reacting too fast. Wait a moment and try again.")
        #expect(hint(reactionHint: .failed)?.text == "Couldn't save your reaction. Try again.")
        #expect(hint(tooLongBy: 1, typing: true) == ComposerHint(text: "Too long to send. Remove 1 character.", error: true))
        #expect(hint(tooLongBy: 12)?.text == "Too long to send. Remove 12 characters.")
        #expect(hint(typing: true, offline: true) == ComposerHint(text: "Ana is typing…", error: false, kind: .typing))
        #expect(hint(offline: true) == ComposerHint(text: "Ana is offline. They'll see your messages when they're back.", error: false, kind: .offline))
        #expect(hint() == nil)
    }

    @Test func sendableNeedsTextOrImagesWithinTheLimit() {
        #expect(isSendable(length: 1, hasImages: false, coolingDown: false, preparingImages: false))
        #expect(!isSendable(length: 0, hasImages: false, coolingDown: false, preparingImages: false))
        #expect(isSendable(length: 0, hasImages: true, coolingDown: false, preparingImages: false))
        #expect(!isSendable(length: messageMaxLength + 1, hasImages: true, coolingDown: false, preparingImages: false))
        #expect(!isSendable(length: 5, hasImages: false, coolingDown: true, preparingImages: false))
        #expect(!isSendable(length: 5, hasImages: false, coolingDown: false, preparingImages: true))
    }

    @Test func theCounterShowsNearTheLimit() {
        #expect(composerCounter(length: 1_799) == nil)
        // Grouped in the device locale, as Android's `NumberFormat.getIntegerInstance()`.
        #expect(composerCounter(length: 1_800) == "\(1_800.formatted(.number.locale(DeviceLocale.current))) / \(2_000.formatted(.number.locale(DeviceLocale.current)))")
        #expect(draftLength("  🔥 ") == 2)
    }

    /// The panel takes the keyboard's place above the home indicator, so the composer stays put.
    @Test func theEmojiPanelIsAsTallAsTheKeyboardAboveTheSafeArea() {
        #expect(emojiPanelHeight(keyboardOverlap: 336, bottomInset: 34) == 302)
        // Hidden, or a hardware keyboard's shortcut bar: keep the last height.
        #expect(emojiPanelHeight(keyboardOverlap: 0, bottomInset: 34) == nil)
        #expect(emojiPanelHeight(keyboardOverlap: 89, bottomInset: 34) == nil)
        #expect(fallbackEmojiPanelHeight == 300)
    }

    /// Back to the keyboard, the panel keeps its space until the keyboard is up over it.
    @Test func thePanelHoldsItsPlaceUntilTheKeyboardIsUp() {
        let open = EmojiPanelState.open
        #expect(open.holdsSpace)
        #expect(open.focused == .toKeyboard)
        #expect(open.keyboardUp == .open)
        #expect(open.focused.holdsSpace)
        #expect(open.focused.keyboardUp == .closed)
        #expect(!EmojiPanelState.closed.holdsSpace)
        #expect(EmojiPanelState.closed.focused == .closed)
        #expect(EmojiPanelState.closed.keyboardUp == .closed)
    }

    @Test func theNewMessagesLineGoesBeforeTheFirstUnread() {
        let messages = [
            ChatMessage(id: "a", seq: 1, fromMe: false, text: "a", createdAt: 0),
            ChatMessage(id: "b", seq: 2, fromMe: true, text: "b", createdAt: 0),
            ChatMessage(id: "c", seq: 3, fromMe: false, text: "c", createdAt: 0),
        ]
        let thread = ChatThread(friendId: "f", messages: messages, load: .loaded, lastReadSeq: 1)
        #expect(firstUnreadSeq(thread, friendOnly: true) == 3)
        #expect(firstUnreadSeq(thread, friendOnly: false) == 2)
        #expect(maxBubbleWidth(listWidth: 402) == (402 - 24) * 0.78)
    }
}
