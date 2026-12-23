import Foundation
import Synchronization
import Testing
import HydraData
import HydraModel
@testable import LeaderboardsFeature

@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
}

private final class RecordingLeaderboardsRepository: LeaderboardsRepository {
    private let base = FakeLeaderboardsRepository()
    private let requests = Mutex((boards: [BoardFilters](), games: [BoardFilters]()))

    var boardRequests: [BoardFilters] { requests.withLock { $0.boards } }
    var gameRequests: [BoardFilters] { requests.withLock { $0.games } }

    var features: AsyncStream<LeaderboardFeatures> { base.features }
    var currentFeatures: LeaderboardFeatures { base.currentFeatures }

    func viewer() async throws -> LeaderboardUser? { try await base.viewer() }

    func globalBoards(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> LeaderboardBundle {
        requests.withLock { $0.boards.append(BoardFilters(period: period, scope: scope)) }
        return try await base.globalBoards(period: period, scope: scope)
    }

    func gameBoards(gameId: String, period: LeaderboardPeriod, scope: LeaderboardScope, take: Int) async throws -> LeaderboardBundle {
        try await base.gameBoards(gameId: gameId, period: period, scope: scope, take: take)
    }

    func myGames(period: LeaderboardPeriod, scope: LeaderboardScope) async throws -> [MyGameRanking] {
        requests.withLock { $0.games.append(BoardFilters(period: period, scope: scope)) }
        return try await base.myGames(period: period, scope: scope)
    }

    func playActivity() async throws -> PlayActivity { try await base.playActivity() }

    func friendStreaks() async throws -> [FriendStreak] { try await base.friendStreaks() }

    func report(entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) async throws -> LeaderboardReportResult {
        try await base.report(entry: entry, context: context, description: description)
    }
}

@MainActor @Suite struct ViewModelTests {
    @Test func rankingTabLoadsBoardsAndGamesWhenSignedIn() async {
        let dependencies = HydraDependencies.fake()
        let model = LeaderboardsViewModel(repository: dependencies.leaderboards, session: dependencies.session, displayPreferences: dependencies.displayPreferences)
        let observing = Task { await model.start() }
        await waitUntil { model.boards.isReady && model.games.isReady && model.me != nil }
        #expect(model.boards.value?.metrics.count == 4)
        #expect(model.games.value?.count == 2)
        #expect(model.me?.id == FakeData.me.id)
        observing.cancel()
    }

    @Test func rankingTabSignedOutSkipsGamesAndFixesGlobalScope() async {
        let dependencies = HydraDependencies.fake(signedIn: false)
        let model = LeaderboardsViewModel(repository: dependencies.leaderboards, session: dependencies.session, displayPreferences: dependencies.displayPreferences)
        let observing = Task { await model.start() }
        await waitUntil { model.boards.isReady }
        model.setScope(.friends)
        #expect(model.filters.scope == .global)
        #expect(model.games.isLoading)
        observing.cancel()
    }

    @Test func rankingTabIsUnavailableWhenRankingsAreOff() async {
        let dependencies = HydraDependencies.fake()
        let repository = FakeLeaderboardsRepository(features: LeaderboardFeatures(known: true, enabled: false, extended: false, reports: false))
        let model = LeaderboardsViewModel(repository: repository, session: dependencies.session, displayPreferences: dependencies.displayPreferences)
        let observing = Task { await model.start() }
        await waitUntil { !model.boards.isLoading }
        #expect(model.boards == .unavailable)
        #expect(model.games == .unavailable)
        repository.setFeatures(LeaderboardFeatures(known: true, enabled: true, extended: true, reports: true))
        await waitUntil { model.boards.isReady }
        #expect(model.boards.isReady)
        observing.cancel()
    }

    @Test func aStoredAllTimeStillOpensRankingsOnTheWeek() async {
        let store = InMemoryKeyValueStore()
        store.set("all", forKey: "hydra_display.leaderboard_period")
        store.set("friends", forKey: "hydra_display.leaderboard_scope")
        let repository = RecordingLeaderboardsRepository()
        let model = LeaderboardsViewModel(repository: repository, session: HydraDependencies.fake().session, displayPreferences: PreferencesDisplayRepository(store: store))
        #expect(model.filters == BoardFilters(period: .week, scope: .friends))
        let observing = Task { await model.start() }
        await waitUntil { model.boards.isReady && model.games.isReady }
        #expect(repository.boardRequests == [BoardFilters(period: .week, scope: .friends)])
        #expect(repository.gameRequests == [BoardFilters(period: .week, scope: .friends)])
        observing.cancel()
    }

    @Test func changingTheScopeReloadsAndRemembersIt() async {
        let store = InMemoryKeyValueStore()
        let dependencies = HydraDependencies.fake()
        let model = LeaderboardsViewModel(repository: dependencies.leaderboards, session: dependencies.session, displayPreferences: PreferencesDisplayRepository(store: store))
        let observing = Task { await model.start() }
        await waitUntil { model.boards.isReady }
        model.setScope(.friends)
        #expect(model.boards.isLoading)
        await waitUntil { model.boards.isReady }
        #expect(model.boards.isReady)
        observing.cancel()
        let relaunched = LeaderboardsViewModel(repository: dependencies.leaderboards, session: dependencies.session, displayPreferences: PreferencesDisplayRepository(store: store))
        #expect(relaunched.filters == BoardFilters(period: .week, scope: .friends))
    }

    @Test func boardReadsItsRouteAndShowsMoreRows() async {
        let dependencies = HydraDependencies.fake()
        let model = BoardViewModel(
            period: "all", scope: "friends", metricId: LeaderboardMetric.games, gameId: "steam:1", title: "Game", coverURL: nil,
            repository: dependencies.leaderboards, session: dependencies.session
        )
        #expect(model.filters == BoardFilters(period: .allTime, scope: .friends))
        #expect(model.game == BoardGame(id: "steam:1", title: "Game", coverUrl: nil))
        let observing = Task { await model.start() }
        await waitUntil { model.boards.isReady }
        model.showMore()
        #expect(model.extraRows == boardStep)
        model.setScope(.global)
        #expect(model.extraRows == 0)
        observing.cancel()
    }

    @Test func boardReportsReachTheOutcomeStream() async {
        let dependencies = HydraDependencies.fake()
        let model = BoardViewModel(
            period: "week", scope: "global", metricId: LeaderboardMetric.playtime, gameId: nil, title: "", coverURL: nil,
            repository: dependencies.leaderboards, session: dependencies.session
        )
        let entry = LeaderboardEntry(rank: 2, value: 1, user: FakeLeaderboardsRepository.leaderboardUser(FakeData.ana))
        let context = LeaderboardReportContext(metric: "playtime", period: .week, scope: .global, gameId: nil)
        model.report(entry, context: context, description: "x")
        var iterator = model.reportOutcomes.stream().makeAsyncIterator()
        let outcome = await iterator.next()
        #expect(outcome == .sent)
    }

    /// The board's toast listener is cancelled whenever a screen is pushed over it. An outcome
    /// that lands meanwhile must reach the next listener (Android's buffered channel), and the
    /// stream must not be dead for good after the first cancellation.
    @Test func reportOutcomesSurviveTheBoardBeingCovered() async {
        let dependencies = HydraDependencies.fake()
        let model = BoardViewModel(
            period: "week", scope: "global", metricId: LeaderboardMetric.playtime, gameId: nil, title: "", coverURL: nil,
            repository: dependencies.leaderboards, session: dependencies.session
        )
        // The board's toast listener, then a screen pushed over it.
        let first = Task { @MainActor in
            for await _ in model.reportOutcomes.stream() {}
        }
        await Task.yield()
        first.cancel()
        _ = await first.value
        // Reported from the sheet while covered, then the board shows again.
        let entry = LeaderboardEntry(rank: 2, value: 1, user: FakeLeaderboardsRepository.leaderboardUser(FakeData.ana))
        model.report(entry, context: LeaderboardReportContext(metric: "playtime", period: .week, scope: .global, gameId: nil), description: "x")
        var iterator = model.reportOutcomes.stream().makeAsyncIterator()
        #expect(await iterator.next() == .sent)
        // And it keeps listening.
        model.report(entry, context: LeaderboardReportContext(metric: "playtime", period: .week, scope: .global, gameId: nil), description: "y")
        #expect(await iterator.next() != nil)
    }

    @Test func statsLoadActivityAndStreaks() async {
        let dependencies = HydraDependencies.fake()
        let model = LeaderboardStatsViewModel(repository: dependencies.leaderboards)
        await model.load()
        #expect(model.activity.value?.currentStreak == 5)
        #expect(model.streaks.value?.count == 2)
        #expect(model.me?.id == FakeData.me.id)
    }

    /// LeaderboardStatsViewModel.kt: loads once; a retry starts over and keeps `me`.
    @Test func statsLoadOnceAndRetryStartsOver() async {
        let dependencies = HydraDependencies.fake()
        let model = LeaderboardStatsViewModel(repository: dependencies.leaderboards)
        await model.load()
        let reloads = model.reloads
        await model.load()
        #expect(model.reloads == reloads)
        model.retry()
        #expect(model.reloads == reloads + 1)
        #expect(model.me != nil)
        await model.load()
        #expect(model.activity.isReady && model.streaks.isReady)
    }

    /// Leaving the screen mid-load drops the load; coming back loads again instead of showing
    /// skeletons forever.
    @Test func boardLoadCancelledByLeavingRestartsOnReturn() async {
        let dependencies = HydraDependencies.fake()
        let model = BoardViewModel(
            period: "week", scope: "global", metricId: LeaderboardMetric.playtime, gameId: nil, title: "", coverURL: nil,
            repository: dependencies.leaderboards, session: dependencies.session
        )
        let shown = Task { await model.start() }
        #expect(model.boards.isLoading)
        shown.cancel()
        await shown.value
        let again = Task { await model.start() }
        await waitUntil { model.boards.isReady }
        #expect(model.boards.isReady)
        again.cancel()
    }

    /// A profile pushed over the board and popped: the board comes back as it was, with no
    /// skeleton and no new load (Android's ViewModel outlives the covered screen).
    @Test func boardComesBackLoaded() async {
        let dependencies = HydraDependencies.fake()
        let model = BoardViewModel(
            period: "week", scope: "global", metricId: LeaderboardMetric.playtime, gameId: nil, title: "", coverURL: nil,
            repository: dependencies.leaderboards, session: dependencies.session
        )
        let shown = Task { await model.start() }
        await waitUntil { model.boards.isReady && model.me != nil }
        let before = model.boards.value
        shown.cancel()
        await shown.value
        let back = Task { await model.start() }
        await Task.yield()
        #expect(model.boards.isReady)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.boards.value == before)
        #expect(model.me != nil)
        back.cancel()
    }

    /// Rankings keeps its scope across a pushed board, and doesn't reload.
    @Test func rankingsComeBackWithTheirFilters() async {
        let dependencies = HydraDependencies.fake()
        let model = LeaderboardsViewModel(repository: dependencies.leaderboards, session: dependencies.session, displayPreferences: dependencies.displayPreferences)
        let shown = Task { await model.start() }
        await waitUntil { model.boards.isReady }
        model.setScope(.friends)
        await waitUntil { model.boards.isReady }
        let filters = model.filters
        shown.cancel()
        await shown.value
        let back = Task { await model.start() }
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.filters == filters)
        #expect(model.boards.isReady)
        back.cancel()
    }
}
