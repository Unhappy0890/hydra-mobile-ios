import Testing
import HydraData
import HydraModel
@testable import ScreenshotsFeature

@MainActor @Suite struct ScreenshotViewModelTests {
    private let me = FakeData.me
    private let clock = ManualClock()
    private func comment(_ id: String, own: Bool = false, hidden: Bool = false) -> ScreenshotComment {
        ScreenshotComment(
            id: id, bodyHtml: "<p>\(id)</p>", createdAt: FakeData.now, editedAt: nil, author: own ? FakeData.me : FakeData.ana,
            authorBannerUrl: nil, votes: VoteTally(upvotes: 1, downvotes: 0, myVote: nil), isHidden: hidden, isOwn: own, canDelete: own
        )
    }

    private func make(
        id: String = "s-1", owner: String? = nil, browse: [String] = [], comments: [ScreenshotComment] = [],
        repository: StubScreenshotsRepository? = nil
    ) -> (ScreenshotViewModel, StubScreenshotsRepository) {
        let ownerId = owner ?? me.id
        let repository = repository ?? StubScreenshotsRepository(base: FakeScreenshotsRepository(comments: ["\(ownerId)/\(id)": comments]))
        return (ScreenshotViewModel(ownerId: ownerId, screenshotId: id, browse: browse, repository: repository) { [clock] in clock.now }, repository)
    }

    private func started(_ model: ScreenshotViewModel) async -> Task<Void, Never> {
        model.begin()
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        return task
    }

    @Test func cachedScreenshotShowsAtOnce() {
        let (model, _) = make()
        #expect(model.current?.id == "s-1")
    }

    @Test func unknownScreenshotLoadsThenIsUnavailable() async {
        let (model, _) = make(id: "missing")
        #expect(model.load == .loading)
        let task = await started(model)
        #expect(model.load == .unavailable)
        task.cancel()
    }

    @Test func withheldAndErrorStates() async {
        let withheld = StubScreenshotsRepository()
        withheld.failures.screenshot = ContentWithheldError("sensitive")
        let (first, _) = make(id: "missing", repository: withheld)
        let a = await started(first)
        #expect(first.load == .withheld)
        a.cancel()

        let broken = StubScreenshotsRepository()
        broken.failures.screenshot = StubScreenshotsRepository.Failure()
        let (second, _) = make(id: "missing", repository: broken)
        let b = await started(second)
        #expect(second.load == .error)
        broken.failures.screenshot = nil
        second.refresh()
        #expect(second.load == .loading)
        await second.settle()
        #expect(second.load == .unavailable)
        b.cancel()
    }

    @Test func quietRefreshKeepsTheCachedScreenshotOnError() async {
        let repository = StubScreenshotsRepository()
        repository.failures.screenshot = StubScreenshotsRepository.Failure()
        let (model, _) = make(repository: repository)
        let task = await started(model)
        #expect(model.current?.id == "s-1")
        task.cancel()
    }

    @Test func neighborsFollowBrowseKeys() {
        let keys = ["a/1", "a/2", "b/3"]
        let (middle, _) = make(id: "2", owner: "a", browse: keys)
        #expect(middle.position == 1)
        #expect(middle.neighbor(-1) == ScreenshotRef(ownerId: "a", screenshotId: "1"))
        #expect(middle.neighbor(1) == ScreenshotRef(ownerId: "b", screenshotId: "3"))
        let (first, _) = make(id: "1", owner: "a", browse: keys)
        #expect(first.neighbor(-1) == nil)
        let (stranger, _) = make(id: "9", owner: "z", browse: keys)
        #expect(stranger.neighbor(1) == nil)
    }

    @Test func commentsLoadAfterTheScreenshot() async {
        let (model, _) = make(comments: [comment("c-1"), comment("c-2")])
        let task = await started(model)
        #expect(model.feed.loaded)
        #expect(model.feed.comments.count == 2)
        #expect(model.feed.total == 2)
        task.cancel()
    }

    @Test func commentFailureCanBeRetried() async {
        let repository = StubScreenshotsRepository(base: FakeScreenshotsRepository(comments: ["u-me/s-1": [comment("c-1")]]))
        repository.failures.comments = true
        let (model, _) = make(repository: repository)
        let task = await started(model)
        #expect(model.feed.failed)
        repository.failures.comments = false
        model.retryComments()
        await model.settle()
        #expect(model.feed.loaded && !model.feed.failed)
        #expect(model.feed.comments.count == 1)
        task.cancel()
    }

    @Test func likeTogglesAndPublishes() async {
        let (model, repository) = make()
        let task = await started(model)
        let before = model.current!
        model.toggleLike()
        #expect(model.current?.likedByMe == true)
        #expect(model.current?.likes == before.likes + 1)
        await model.settle()
        #expect(repository.cached(ownerId: me.id, screenshotId: "s-1")?.likedByMe == true)
        clock.elapsed += .milliseconds(500)
        model.toggleLike()
        await model.settle()
        #expect(model.current?.likedByMe == false)
        #expect(model.current?.likes == before.likes)
        task.cancel()
    }

    /// Kotlin drops a quiet refresh's answer when `load` changed meanwhile. `replace` changed it
    /// without telling, so a slow refresh put back the screenshot as it was before the like.
    @Test func aSlowQuietRefreshDoesNotUndoALike() async {
        let repository = StubScreenshotsRepository()
        repository.failures.screenshotDelay = .milliseconds(200)
        let (model, _) = make(repository: repository)
        let before = model.current!
        model.begin()
        model.toggleLike()
        await model.settle()
        #expect(model.current?.likedByMe == !before.likedByMe)
        #expect(model.current?.likes == before.likes + 1)
        #expect(repository.cached(ownerId: me.id, screenshotId: "s-1")?.likedByMe == !before.likedByMe)
    }

    /// The detail's `.task` is cancelled whenever the image viewer covers it or a profile is
    /// pushed. With an `AsyncStream` that finished the events, so Delete neither toasted nor popped.
    @Test func eventsStillArriveAfterTheScreenStopsListening() async {
        let (model, _) = make()
        let task = await started(model)
        let screen = Task { for await _ in model.events.stream() {} }
        await Task.yield()
        screen.cancel()
        await screen.value
        model.delete()
        await model.settle()
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .deleted)
        task.cancel()
    }

    /// The image viewer or a pushed profile stops the detail's `.task`; coming back restarts it.
    /// Android loads once in `init`: no second fetch, and the comments stay as they were.
    @Test func comingBackDoesNotReload() async {
        let (model, repository) = make(comments: [comment("c-1")])
        let first = await started(model)
        first.cancel()
        await first.value
        let again = Task { await model.start() }
        await Task.yield()
        #expect(model.feed.loaded && model.feed.comments.count == 1)
        await model.settle()
        #expect(repository.fetches.screenshot == 1)
        #expect(model.feed.comments.count == 1)
        again.cancel()
    }

    @Test func toastTones() {
        #expect(ScreenshotEvent.saved.tone == .success)
        #expect(ScreenshotEvent.commentPosted.tone == .success)
        #expect(ScreenshotEvent.descriptionHidden.tone == .notice)
        #expect(ScreenshotEvent.commentHidden.tone == .notice)
        #expect(ScreenshotEvent.alreadyReported.tone == .notice)
        #expect(ScreenshotEvent.saveFailed.tone == .failure)
        #expect(ScreenshotEvent.commentHidden.toastStyle == .info)
    }

    /// Kotlin and the API count UTF-16 units: 250 emoji fill a 500 comment.
    @Test func draftLimitCountsLikeKotlin() {
        let (model, _) = make()
        model.updateDraft(String(repeating: "😀", count: 251))
        #expect(model.draft.text == String(repeating: "😀", count: 250))
        #expect(model.draft.text.kotlinLength == 500)
        #expect(model.draft.canSubmit)
        #expect(!CommentDraft(text: String(repeating: "é😀", count: 167)).canSubmit)
    }

    @Test func failedLikeRollsBack() async {
        let (model, repository) = make()
        repository.failures.setLiked = true
        let task = await started(model)
        let before = model.current!
        model.toggleLike()
        await model.settle()
        #expect(model.current?.likedByMe == before.likedByMe)
        #expect(model.current?.likes == before.likes)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .likeFailed)
        task.cancel()
    }

    @Test func postingAddsTheCommentAndCountsIt() async {
        let (model, _) = make()
        let task = await started(model)
        model.updateDraft("Nice shot & <b>wow</b>")
        #expect(model.draft.canSubmit)
        model.submit()
        #expect(model.draft.submitting)
        await model.settle()
        #expect(model.draft == CommentDraft())
        #expect(model.feed.comments.count == 1)
        #expect(model.feed.comments[0].bodyHtml == "<p>Nice shot &amp; &lt;b&gt;wow&lt;/b&gt;</p>")
        #expect(model.feed.total == 1)
        #expect(model.current?.comments == 1)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .commentPosted)
        task.cancel()
    }

    @Test func hiddenCommentIsNotCounted() async {
        let (model, repository) = make()
        let hidden = comment("h", own: true, hidden: true)
        repository.failures.postComment = .posted(comment: hidden, hidden: true)
        let task = await started(model)
        model.updateDraft("hi")
        model.submit()
        await model.settle()
        #expect(model.feed.comments.count == 1)
        #expect(model.feed.total == 0)
        #expect(model.current?.comments == 0)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .commentHidden)
        task.cancel()
    }

    @Test func rejectedCommentKeepsTheDraft() async {
        let (model, repository) = make()
        repository.failures.postComment = .rateLimited
        let task = await started(model)
        model.updateDraft("hi")
        model.submit()
        await model.settle()
        #expect(model.draft.text == "hi")
        #expect(!model.draft.submitting)
        #expect(model.feed.comments.isEmpty)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .commentRateLimited)
        task.cancel()
    }

    @Test func draftIsCapped() {
        let (model, _) = make()
        model.updateDraft(String(repeating: "a", count: 900))
        #expect(model.draft.text.count == commentMaxLength)
    }

    @Test func editingReplacesTheComment() async {
        let own = comment("c-1", own: true)
        let (model, _) = make(comments: [own])
        let task = await started(model)
        model.startEditing(own)
        #expect(model.draft.text == "c-1")
        model.updateDraft("edited")
        model.submit()
        await model.settle()
        #expect(model.feed.comments.count == 1)
        #expect(model.feed.comments[0].bodyHtml == "<p>edited</p>")
        #expect(model.draft == CommentDraft())
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .commentUpdated)
        task.cancel()
    }

    @Test func deletingACommentUpdatesCounts() async {
        let own = comment("c-1", own: true)
        let (model, _) = make(comments: [own])
        let task = await started(model)
        model.startEditing(own)
        model.deleteComment(own)
        await model.settle()
        #expect(model.feed.comments.isEmpty)
        #expect(model.feed.total == 0)
        #expect(model.draft == CommentDraft())
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .commentDeleted)
        task.cancel()
    }

    @Test func votingUpdatesTheTallyAndRollsBackOnFailure() async {
        let c = comment("c-1")
        let (model, repository) = make(comments: [c])
        let task = await started(model)
        model.vote(c, .up)
        #expect(model.feed.comments[0].votes.myVote == .up)
        await model.settle()
        #expect(model.feed.comments[0].votes.upvotes == 2)

        repository.failures.vote = true
        clock.elapsed += .milliseconds(500)
        model.vote(model.feed.comments[0], .down)
        await model.settle()
        #expect(model.feed.comments[0].votes.myVote == .up)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .voteFailed)
        task.cancel()
    }

    @Test func savingKeepsLikeStateAndOwner() async {
        let (model, _) = make()
        let task = await started(model)
        model.save(ScreenshotEdit(description: "Changed", isSpoiler: true))
        await model.settle()
        #expect(model.current?.description == "Changed")
        #expect(model.current?.isSpoiler == true)
        #expect(model.current?.owner == me)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .saved)
        task.cancel()
    }

    @Test func deleteAnnouncesItself() async {
        let (model, repository) = make()
        let task = await started(model)
        model.delete()
        await model.settle()
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .deleted)
        #expect(repository.cached(ownerId: me.id, screenshotId: "s-1") == nil)
        task.cancel()
    }

    @Test func reportingTellsTheResult() async {
        let (model, _) = make(id: "s-2", owner: FakeData.ana.id)
        let task = await started(model)
        model.report(reason: .spam, description: "")
        await model.settle()
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .reported)
        task.cancel()
    }

    @Test func everyEventHasCopy() {
        let all: [ScreenshotEvent] = [
            .likeFailed, .reported, .alreadyReported, .reportRateLimited, .reportFailed, .saved, .descriptionHidden, .titleNotAllowed,
            .saveRateLimited, .saveFailed, .deleted, .deleteFailed, .commentPosted, .commentUpdated, .commentHidden, .commentRateLimited,
            .commentNotAllowed, .commentFailed, .commentDeleted, .commentDeleteFailed, .voteFailed, .commentReported,
        ]
        #expect(all.allSatisfy { !$0.message.isEmpty })
        #expect(Set(all.map(\.message)).count == all.count)
    }
}
