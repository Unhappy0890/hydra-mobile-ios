import Foundation
import Observation
import HydraData
import HydraModel
import HydraUI

/// Why the composer's hint line shows what it does, besides typing and offline.
enum ReactionHint: Sendable { case failed, rateLimited }

/// A friend action (undo friendship, block) settled: `done` leaves the conversation, otherwise a
/// toast says it didn't go through. Kotlin's `friendActionResults` channel, as a value the screen
/// reacts to once per outcome.
struct FriendActionOutcome: Equatable, Sendable {
    let done: Bool
    let id = UUID()
}

/// Android's `ConversationViewModel`: one direct conversation, its composer and its sheets.
@MainActor @Observable
final class ConversationViewModel {
    let friend: UserSummary

    private(set) var thread: ChatThread
    /// The friend as the friends list has them now: presence, game. Nil once you're not friends.
    private(set) var friendState: Friend?
    private(set) var typing: Bool
    private(set) var trustedHosts: Set<String>
    /// The API takes images right now.
    private(set) var imagesEnabled: Bool

    /// Images waiting in the composer, sent with the draft.
    private(set) var draftImages: [ChatDraftImage] = []
    /// Picked images are being scaled down; the image button waits meanwhile.
    private(set) var preparingImages = false
    /// Why picked images weren't all added, for a few seconds.
    private(set) var imageError: ChatImageError?

    /// The message being reported, by seq; nil when the report sheet is closed.
    private(set) var reportSeq: Int?
    private(set) var reportSending = false
    /// Why the last report wasn't sent: `.failed` or `.rateLimited`.
    private(set) var reportError: ChatReportResult?
    /// Counts the reports that went through, so the screen confirms each one (Kotlin's `reportSent`).
    private(set) var reportsSent = 0

    private(set) var draft = ""
    private(set) var replyToSeq: Int?
    /// Sending waits until then (epoch millis) after the rate limit is hit.
    private(set) var cooldownUntil: Int64 = 0
    private(set) var reactionHint: ReactionHint?
    /// Your recent emoji picks, newest first; this session only.
    private(set) var recentEmoji = defaultRecentEmoji
    /// Counts the sends the composer refused (too long, cooling down), so it shakes once for each.
    private(set) var composerShakes = 0
    private(set) var friendActionOutcome: FriendActionOutcome?

    @ObservationIgnored private let chat: any ChatRepository
    @ObservationIgnored private let friends: any FriendsRepository
    @ObservationIgnored private let now: @Sendable () -> Int64
    @ObservationIgnored private let hintDuration: Duration
    @ObservationIgnored private var opened = false
    @ObservationIgnored private var reacting = Set<Int>()
    @ObservationIgnored private var hintTask: Task<Void, Never>?
    @ObservationIgnored private var imageErrorTask: Task<Void, Never>?
    /// Kotlin's `viewModelScope`: work that outlives the screen's `.task` (a push on top cancels
    /// that), cancelled when the view model goes.
    @ObservationIgnored private var jobs: [UUID: Task<Void, Never>] = [:]

    init(
        friend: UserSummary,
        chat: any ChatRepository,
        friends: any FriendsRepository,
        now: @escaping @Sendable () -> Int64 = currentEpochMillis,
        hintDuration: Duration = .seconds(5)
    ) {
        self.friend = friend
        self.chat = chat
        self.friends = friends
        self.now = now
        self.hintDuration = hintDuration
        // Plain reads of what the streams would replay first, so the first frame isn't a spinner.
        thread = chat.currentThread(friendId: friend.id)
        typing = chat.currentTyping.contains(friend.id)
        trustedHosts = chat.currentTrustedLinkHosts
        imagesEnabled = chat.currentImagesEnabled
    }

    isolated deinit {
        for job in jobs.values { job.cancel() }
        hintTask?.cancel()
        imageErrorTask?.cancel()
        chat.discardImages(images: draftImages)
    }

    /// Opens the conversation the first time, then follows it until the screen goes away.
    func start() async {
        if !opened {
            opened = true
            launch { [chat, friend] in try? await chat.open(friend: friend) }
        }
        await withDiscardingTaskGroup { group in
            group.addTask { await self.observeThread() }
            group.addTask { await self.observeFriend() }
            group.addTask { await self.observeTyping() }
            group.addTask { await self.observeTrustedHosts() }
            group.addTask { await self.observeImagesEnabled() }
        }
    }

    private func observeThread() async {
        for await thread in chat.thread(friendId: friend.id) where thread != self.thread { self.thread = thread }
    }

    private func observeFriend() async {
        for await list in friends.friends() {
            let state = list.first { $0.user.id == friend.id }
            if state != friendState { friendState = state }
        }
    }

    private func observeTyping() async {
        for await typingNow in chat.typing {
            let typing = typingNow.contains(friend.id)
            if typing != self.typing { self.typing = typing }
        }
    }

    private func observeTrustedHosts() async {
        for await hosts in chat.trustedLinkHosts where hosts != trustedHosts { trustedHosts = hosts }
    }

    private func observeImagesEnabled() async {
        for await enabled in chat.imagesEnabled where enabled != imagesEnabled { imagesEnabled = enabled }
    }

    func retryLoad() {
        launch { [chat, friend] in try? await chat.open(friend: friend) }
    }

    // MARK: Friend actions

    func undoFriendship() {
        friendAction { [friends, friend] in try await friends.undoFriendship(userId: friend.id) }
    }

    func blockFriend() {
        friendAction { [friends, friend] in try await friends.blockUser(userId: friend.id) }
    }

    private func friendAction(_ action: @escaping @Sendable () async throws -> Bool) {
        launch {
            let done: Bool
            do {
                done = try await action()
            } catch is CancellationError {
                return
            } catch {
                done = false
            }
            self.friendActionOutcome = FriendActionOutcome(done: done)
        }
    }

    // MARK: Composer

    func onDraftChange(_ text: String) {
        draft = text
        if !text.isBlank { chat.notifyTyping(friendId: friend.id) }
    }

    func send() {
        let text = draft.trimmed
        let images = draftImages
        if (text.isEmpty && images.isEmpty) || preparingImages || !thread.canSend { return }
        if text.utf16.count > messageMaxLength || now() < cooldownUntil {
            composerShakes += 1
            return
        }
        let reply = replyToSeq
        draft = ""
        replyToSeq = nil
        draftImages = []
        launch { [chat, friend] in
            guard let result = try? await chat.send(friend: friend, text: text, replyToSeq: reply, images: images) else { return }
            switch result {
            case let .rateLimited(untilMillis, kept):
                if !kept { self.restore(text, reply, images) }
                self.cooldownUntil = untilMillis
                self.composerShakes += 1
            case .notFriends:
                self.restore(text, reply, images)
            case .sent, .failed:
                break
            }
        }
    }

    /// Puts a message the API turned away back in the composer, unless something new was written.
    private func restore(_ text: String, _ reply: Int?, _ images: [ChatDraftImage]) {
        if !draft.isBlank || !draftImages.isEmpty {
            chat.discardImages(images: images)
            return
        }
        draft = text
        replyToSeq = reply
        draftImages.append(contentsOf: images)
    }

    func retry(messageId: String) {
        launch { [chat, friend] in
            if case let .rateLimited(untilMillis, _) = try? await chat.retry(friendId: friend.id, messageId: messageId) {
                self.cooldownUntil = untilMillis
            }
        }
    }

    /// Drops one of your messages with images that wasn't sent.
    func dismiss(messageId: String) {
        launch { [chat, friend] in _ = try? await chat.dismiss(friendId: friend.id, messageId: messageId) }
    }

    /// Adds picked images (file URLs) to the composer, scaled down and stripped of metadata.
    /// `onRead` runs once they've been read, or straight away when nothing was taken.
    func addImages(uris: [String], onRead: @escaping @MainActor () -> Void = {}) {
        if uris.isEmpty || preparingImages {
            onRead()
            return
        }
        preparingImages = true
        launch { [chat] in
            defer {
                self.preparingImages = false
                onRead()
            }
            guard let pick = try? await chat.prepareImages(uris: uris, held: self.draftImages) else { return }
            self.draftImages.append(contentsOf: pick.images)
            if let error = pick.error { self.showImageError(error) }
        }
    }

    /// The photo picker's path: `load` copies the picked images to files first, and the image
    /// button waits for that too. The copies are deleted once they've been read.
    func addImages(loading load: @escaping @Sendable () async -> [URL]) {
        if preparingImages { return }
        preparingImages = true
        launch {
            let files = await load()
            self.preparingImages = false
            self.addImages(uris: files.map(\.absoluteString)) {
                for file in files { try? FileManager.default.removeItem(at: file) }
            }
        }
    }

    func toggleSpoiler(imageId: String) {
        guard let index = draftImages.firstIndex(where: { $0.id == imageId }) else { return }
        draftImages[index].spoiler.toggle()
    }

    func removeImage(imageId: String) {
        guard let index = draftImages.firstIndex(where: { $0.id == imageId }) else { return }
        let image = draftImages.remove(at: index)
        chat.discardImages(images: [image])
    }

    private func showImageError(_ error: ChatImageError) {
        imageError = error
        imageErrorTask?.cancel()
        imageErrorTask = Task { [hintDuration] in
            guard (try? await Task.sleep(for: hintDuration)) != nil else { return }
            self.imageError = nil
        }
    }

    // MARK: Reports

    func startReport(seq: Int) {
        reportSeq = seq
        reportError = nil
    }

    /// A report on its way can't be called back, so the sheet stays until it settles.
    func cancelReport() {
        if !reportSending { reportSeq = nil }
    }

    func sendReport(reason: ChatReportReason, details: String) {
        guard let seq = reportSeq, !reportSending else { return }
        reportSending = true
        reportError = nil
        launch { [chat, friend] in
            let result = (try? await chat.report(friendId: friend.id, seq: seq, reason: reason, details: details)) ?? .failed
            self.reportSending = false
            if result == .sent {
                self.reportSeq = nil
                self.reportsSent += 1
            } else {
                self.reportError = result
            }
        }
    }

    /// Editing the report clears a failure, but not the limit: that only passes with time.
    func clearReportError() {
        if reportError == .failed { reportError = nil }
    }

    // MARK: Reactions and emoji

    /// Picking your current reaction takes it back; any other replaces it.
    func react(seq: Int, emoji: String) {
        guard reacting.insert(seq).inserted else { return }
        rememberEmoji(emoji)
        let mine = thread.messages.first { $0.seq == seq }?.reactions.first { $0.fromMe }?.emoji
        launch { [chat, friend] in
            defer { self.reacting.remove(seq) }
            let result: ChatReactResult
            do {
                result = try await chat.react(friendId: friend.id, seq: seq, emoji: emoji == mine ? nil : emoji)
            } catch {
                return
            }
            switch result {
            case .saved: break
            case .rateLimited: self.showHint(.rateLimited)
            case .failed: self.showHint(.failed)
            }
        }
    }

    func insertEmoji(_ emoji: String) {
        rememberEmoji(emoji)
        onDraftChange(draft + emoji)
    }

    private func rememberEmoji(_ emoji: String) {
        recentEmoji.removeAll { $0 == emoji }
        recentEmoji.insert(emoji, at: 0)
        if recentEmoji.count > Self.recentEmojiCount { recentEmoji.removeLast(recentEmoji.count - Self.recentEmojiCount) }
    }

    private func showHint(_ hint: ReactionHint) {
        reactionHint = hint
        hintTask?.cancel()
        hintTask = Task { [hintDuration] in
            guard (try? await Task.sleep(for: hintDuration)) != nil else { return }
            self.reactionHint = nil
        }
    }

    // MARK: Replies, paging, read state

    func replyTo(seq: Int) {
        replyToSeq = seq
    }

    func cancelReply() {
        replyToSeq = nil
    }

    func loadOlder() {
        launch { [chat, friend] in try? await chat.loadOlder(friendId: friend.id) }
    }

    func markRead() {
        chat.markRead(friendId: friend.id)
    }

    func onVisible(_ visible: Bool) {
        chat.setVisibleConversation(friendId: visible ? friend.id : nil)
    }

    func trustHost(_ host: String) {
        chat.trustLinkHost(host: host)
    }

    // MARK: Support

    /// Runs `work` on the main actor until it ends or the view model goes (Kotlin's `viewModelScope.launch`).
    private func launch(_ work: @escaping @MainActor () async -> Void) {
        let id = UUID()
        jobs[id] = Task { [weak self] in
            await work()
            self?.jobs[id] = nil
        }
    }

    private static let recentEmojiCount = 16
}

private extension String {
    /// Kotlin's `trim()`.
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Kotlin's `isBlank()`.
    var isBlank: Bool { trimmed.isEmpty }
}
