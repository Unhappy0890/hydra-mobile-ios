import Foundation
import Testing
import HydraData
import HydraModel
@testable import ScreenshotsFeature

@MainActor @Suite struct GameScreenshotsViewModelTests {
    private let game = FakeData.witcher
    private let clock = ManualClock()

    private func model(mine: Bool = false, repository: StubScreenshotsRepository = StubScreenshotsRepository()) -> GameScreenshotsViewModel {
        GameScreenshotsViewModel(gameId: game.id, title: game.title, mine: mine, repository: repository) { [clock] in clock.now }
    }

    @Test func startsOnTheRequestedTab() {
        #expect(model().state.tab == .community)
        #expect(model(mine: true).state.tab == .mine)
        #expect(model().state.hideSpoilers)
    }

    @Test func communityLoadsOnStart() async {
        let model = model()
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        task.cancel()
        #expect(model.state.community.loaded)
        #expect(!model.state.community.loading)
        #expect(model.state.community.screenshots.map(\.id) == ["s-1", "s-3"])
        #expect(!model.state.mine.loaded)
    }

    @Test func mineOnlyLoadsWhenOpened() async {
        let model = model(mine: true)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        #expect(model.state.mine.screenshots.map(\.id) == ["s-1"])
        #expect(!model.state.community.loaded)
        model.selectTab(.community)
        await model.settle()
        #expect(model.state.community.loaded)
        task.cancel()
    }

    @Test func failureThenRetry() async {
        let repository = StubScreenshotsRepository()
        repository.failures.list = true
        let model = model(repository: repository)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        #expect(model.state.community.failed)
        #expect(!model.state.community.loaded)
        repository.failures.list = false
        model.retry()
        await model.settle()
        #expect(!model.state.community.failed)
        #expect(model.state.community.loaded)
        task.cancel()
    }

    @Test func pagingAppendsWithoutDuplicates() async {
        let repository = StubScreenshotsRepository()
        let all = (0..<4).map { FakeData.screenshot("p-\($0)", owner: FakeData.ana) }
        repository.page([Array(all[0..<2]), Array(all[1..<4])])
        let model = model(repository: repository)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        #expect(model.state.community.nextCursor == "1")
        model.loadMore()
        await model.settle()
        #expect(model.state.community.screenshots.map(\.id) == ["p-0", "p-1", "p-2", "p-3"])
        #expect(model.state.community.nextCursor == nil)
        model.loadMore()
        #expect(!model.state.community.loading)
        task.cancel()
    }

    @Test func failedNextPageKeepsWhatIsShown() async {
        let repository = StubScreenshotsRepository()
        repository.page([[FakeData.screenshot("p-0", owner: FakeData.ana)], [FakeData.screenshot("p-1", owner: FakeData.ana)]])
        let model = model(repository: repository)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        repository.failures.list = true
        model.loadMore()
        await model.settle()
        #expect(model.state.community.failed)
        #expect(model.state.community.loaded)
        #expect(model.state.community.screenshots.count == 1)
        task.cancel()
    }

    @Test func changingSortReloadsFromTheStart() async {
        let model = model()
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        model.setSort(.top)
        #expect(model.state.community.loading)
        #expect(model.state.community.screenshots.isEmpty)
        await model.settle()
        #expect(model.state.sort == .top)
        #expect(model.state.community.loaded)
        task.cancel()
    }

    @Test func pullToRefreshKeepsWhatIsShown() async {
        let model = model()
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        let refresh = Task { await model.pullToRefresh() }
        await Task.yield()
        #expect(!model.state.community.screenshots.isEmpty)
        await refresh.value
        #expect(!model.refreshing)
        task.cancel()
    }

    @Test func likeIsOptimisticAndSticks() async {
        let model = model()
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        let shot = model.state.community.screenshots[1]
        model.toggleLike(shot)
        #expect(model.state.community.screenshots[1].likedByMe)
        #expect(model.state.community.screenshots[1].likes == shot.likes + 1)
        await model.settle()
        #expect(model.state.community.screenshots[1].likedByMe)
        task.cancel()
    }

    @Test func failedLikeRollsBackAndTellsTheScreen() async {
        let repository = StubScreenshotsRepository()
        repository.failures.setLiked = true
        let model = model(repository: repository)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        let shot = model.state.community.screenshots[0]
        model.toggleLike(shot)
        await model.settle()
        #expect(model.state.community.screenshots[0].likedByMe == shot.likedByMe)
        #expect(model.state.community.screenshots[0].likes == shot.likes)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .likeFailed)
        task.cancel()
    }

    @Test func fiveFastLikeTapsSendOneRequest() async {
        let repository = StubScreenshotsRepository()
        let model = model(repository: repository)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        for _ in 0..<5 {
            model.toggleLike(model.state.community.screenshots[1])
            await model.settle()
        }
        #expect(repository.likeRequests == 1)
        #expect(model.state.community.screenshots[1].likedByMe)
        clock.elapsed += .milliseconds(500)
        model.toggleLike(model.state.community.screenshots[1])
        await model.settle()
        #expect(repository.likeRequests == 2)
        #expect(!model.state.community.screenshots[1].likedByMe)
        task.cancel()
    }

    @Test func pendingScreenshotsCannotBeLiked() async {
        let model = model()
        var shot = FakeData.screenshot("x", owner: FakeData.ana)
        shot.moderation = .pending
        model.toggleLike(shot)
        await model.settle()
        #expect(!model.state.community.screenshots.contains { $0.likedByMe })
    }

    @Test func deleteAllMineClearsAndReports() async {
        let model = model(mine: true)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        #expect(model.state.mine.screenshots.count == 1)
        model.deleteAllMine()
        #expect(model.state.deletingMine)
        await model.settle()
        #expect(!model.state.deletingMine)
        #expect(model.state.mine.screenshots.isEmpty)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .mineDeleted(.deleted(count: 1)))
        task.cancel()
    }

    @Test func deleteAllMineReportsWithoutWaitingForTheReload() async {
        let repository = StubScreenshotsRepository()
        let model = model(mine: true, repository: repository)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        repository.failures.mineDelay = .seconds(30)
        model.deleteAllMine()
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .mineDeleted(.deleted(count: 1)))
        #expect(!model.state.deletingMine)
        #expect(model.state.mine.loading)
        #expect(model.state.mine.screenshots.isEmpty)
        task.cancel()
    }

    /// The grid's `.task` is cancelled on every push (opening a screenshot). With an `AsyncStream`
    /// that finished the events, so a failed like after coming back showed nothing.
    @Test func eventsStillArriveAfterTheScreenStopsListening() async {
        let repository = StubScreenshotsRepository()
        repository.failures.setLiked = true
        let model = model(repository: repository)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        let screen = Task { for await _ in model.events.stream() {} }
        await Task.yield()
        screen.cancel()
        await screen.value
        model.toggleLike(model.state.community.screenshots[0])
        await model.settle()
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .likeFailed)
        task.cancel()
    }

    @Test func deleteAllMineFailureKeepsTheFeed() async {
        let repository = StubScreenshotsRepository()
        repository.failures.deleteMine = .rateLimited
        let model = model(mine: true, repository: repository)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        model.deleteAllMine()
        await model.settle()
        #expect(model.state.mine.screenshots.count == 1)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .mineDeleted(.rateLimited))
        task.cancel()
    }

    @Test func deletesElsewhereLeaveTheFeed() async {
        let repository = StubScreenshotsRepository()
        let model = model(repository: repository)
        model.begin()
        let task = Task { await model.start() }
        await model.settle()
        _ = try? await repository.delete(screenshotId: "s-3")
        for _ in 0..<20 where model.state.community.screenshots.contains(where: { $0.id == "s-3" }) { await Task.yield() }
        #expect(!model.state.community.screenshots.contains { $0.id == "s-3" })
        task.cancel()
    }

    /// Opening a screenshot covers the grid and stops its `.task`. A like or a delete made there
    /// must still reach the grid, as Kotlin's view-model-scoped `changes` collector does.
    @Test func editsMadeWhileCoveredStillReachTheGrid() async {
        let repository = StubScreenshotsRepository()
        let model = model(repository: repository)
        model.begin()
        let screen = Task { await model.start() }
        await model.settle()
        screen.cancel()
        await screen.value
        _ = try? await repository.delete(screenshotId: "s-3")
        for _ in 0..<50 where model.state.community.screenshots.contains(where: { $0.id == "s-3" }) { await Task.yield() }
        #expect(!model.state.community.screenshots.contains { $0.id == "s-3" })
    }

    /// Coming back from a screenshot restarts the `.task`: no reload, no blank feed.
    @Test func comingBackDoesNotReload() async {
        let repository = StubScreenshotsRepository()
        let model = model(repository: repository)
        model.begin()
        let first = Task { await model.start() }
        await model.settle()
        first.cancel()
        await first.value
        let shown = model.state.community.screenshots
        let again = Task { await model.start() }
        await Task.yield()
        #expect(model.state.community.screenshots == shown)
        #expect(!model.state.community.loading)
        await model.settle()
        #expect(repository.fetches.list == 1)
        again.cancel()
    }

    @Test func bulkDeleteMessages() {
        #expect(GameScreenshotsContent.message(for: .deleted(count: 1)) == "Deleted 1 screenshot")
        #expect(GameScreenshotsContent.message(for: .deleted(count: 3)) == "Deleted 3 screenshots")
    }

    @Test func countsTakeRussianPluralForms() {
        func ru(_ value: String.LocalizationValue) -> String {
            String(localized: LocalizedStringResource(value, locale: Locale(identifier: "ru"), bundle: .atURL(Bundle.module.bundleURL)))
        }
        #expect(ru("Deleted \(1) screenshots") == "Удалён 1 скриншот")
        #expect(ru("Deleted \(3) screenshots") == "Удалено 3 скриншота")
        #expect(ru("\(5) comments") == "5 комментариев")
        #expect(ru("\(21) comments") == "21 комментарий")
    }
}
