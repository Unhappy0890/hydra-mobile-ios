import Foundation
import Testing
import HydraData
import HydraModel
@testable import LeaderboardsFeature

@MainActor
private func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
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

    @Test func changingThePeriodReloadsAndRemembersIt() async {
        let dependencies = HydraDependencies.fake()
        let model = LeaderboardsViewModel(repository: dependencies.leaderboards, session: dependencies.session, displayPreferences: dependencies.displayPreferences)
        let observing = Task { await model.start() }
        await waitUntil { model.boards.isReady }
        model.setPeriod(.allTime)
        #expect(model.boards.isLoading)
        await waitUntil { model.boards.isReady }
        #expect(model.filters.period == .allTime)
        #expect(dependencies.displayPreferences.currentPreferences.leaderboardPeriod == .allTime)
        observing.cancel()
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
        model.report(entry, context: LeaderboardReportContext(metric: "playtime", period: .week, scope: .global, gameId: nil), description: "x")
        var iterator = model.reports.makeAsyncIterator()
        let outcome = await iterator.next()
        #expect(outcome == .sent)
    }

    @Test func statsLoadActivityAndStreaks() async {
        let dependencies = HydraDependencies.fake()
        let model = LeaderboardStatsViewModel(repository: dependencies.leaderboards)
        await model.start()
        await waitUntil { model.activity.isReady && model.streaks.isReady }
        #expect(model.activity.value?.currentStreak == 5)
        #expect(model.streaks.value?.count == 2)
    }
}
