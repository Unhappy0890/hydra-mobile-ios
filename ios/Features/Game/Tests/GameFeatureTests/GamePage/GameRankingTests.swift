import Foundation
import Testing
import HydraData
import HydraModel
@testable import GameFeature

@MainActor
@Suite struct GameRankingViewModelTests {
    private func makeModel(
        gameId: String = FakeData.witcher.id,
        features: LeaderboardFeatures = LeaderboardFeatures(known: true, enabled: true, extended: true, reports: true),
        signedIn: Bool = true
    ) -> GameRankingViewModel {
        GameRankingViewModel(
            gameId: gameId,
            repository: FakeLeaderboardsRepository(features: features),
            session: FakeSessionRepository(signedIn: signedIn)
        )
    }

    @Test func showsTheBoardForARankedGame() async {
        let model = makeModel()
        model.start()
        #expect(await eventually { model.uiState.board.metric != nil })
        #expect(model.uiState.visible)
        #expect(model.uiState.board.metric?.id == LeaderboardMetric.playtime)
        #expect(model.uiState.viewer != nil)
    }

    @Test func hiddenWhenTheGameHasNoBoard() async {
        let model = makeModel(gameId: "gog:123")
        model.start()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(!model.uiState.visible)
    }

    @Test func hiddenWhenLeaderboardsAreOff() async {
        let model = makeModel(features: LeaderboardFeatures(known: true, enabled: false, extended: false, reports: false))
        model.start()
        try? await Task.sleep(for: .milliseconds(100))
        #expect(!model.uiState.visible)
    }

    @Test func guestsOnlySeeTheGlobalBoard() async {
        let model = makeModel(signedIn: false)
        model.start()
        #expect(await eventually { model.uiState.board.metric != nil })
        model.setScope(.friends)
        #expect(await eventually { model.uiState.board.metric != nil })
        #expect(model.uiState.scope == .global)
        #expect(model.uiState.viewer == nil)
    }

    @Test func metricsOnlyShowExtended() async {
        let model = makeModel(features: LeaderboardFeatures(known: true, enabled: true, extended: false, reports: true))
        model.start()
        #expect(await eventually { model.uiState.board.metric != nil })
        #expect(model.uiState.metrics.isEmpty)
        #expect(model.uiState.scope == .global)
    }

    @Test func selectingAMetricUsesTheLoadedBoards() async {
        let model = makeModel()
        model.start()
        #expect(await eventually { model.uiState.board.metric != nil })
        guard let other = model.uiState.metrics.first(where: { $0.id != LeaderboardMetric.playtime }) else {
            Issue.record("The fake has one metric only")
            return
        }
        model.selectMetric(other.id)
        #expect(model.uiState.board.metric?.id == other.id)
        #expect(model.metricId == other.id)
        // A new period keeps the chosen metric.
        model.setPeriod(.allTime)
        #expect(await eventually { model.uiState.board.metric != nil })
        #expect(model.uiState.board.metric?.id == other.id)
        #expect(model.uiState.period == .allTime)
    }
}

@Suite struct RankingRowsLayoutTests {
    private let me = LeaderboardUser(id: "me", displayName: "Me", avatarUrl: nil, bannerUrl: nil)

    private func entry(_ rank: Int, _ id: String, value: Double = 100) -> LeaderboardEntry {
        LeaderboardEntry(rank: rank, value: value, user: LeaderboardUser(id: id, displayName: id, avatarUrl: nil, bannerUrl: nil))
    }

    private func board(_ entries: [LeaderboardEntry], viewer: LeaderboardViewer? = nil) -> Leaderboard {
        Leaderboard(entries: entries, viewer: viewer, total: entries.count, weekStart: nil, weekEnd: nil)
    }

    @Test func emptyBoardSaysWhy() {
        #expect(RankingRowsLayout(board: board([]), viewer: me, scope: .friends, period: .week).message == .emptyFriends)
        #expect(RankingRowsLayout(board: board([]), viewer: me, scope: .global, period: .week).message == .emptyWeek)
        #expect(RankingRowsLayout(board: board([]), viewer: me, scope: .global, period: .allTime).message == .emptyAll)
        #expect(RankingRowsLayout(board: board([]), viewer: nil, scope: .global, period: .allTime).empty)
    }

    @Test func showsTheTopFiveAndYouBelowAGap() {
        let entries = (1...5).map { entry($0, "u\($0)") } + [entry(9, "me")]
        let layout = RankingRowsLayout(board: board(entries), viewer: me, scope: .global, period: .week)
        #expect(layout.top.map(\.rank) == [1, 2, 3, 4, 5])
        #expect(layout.viewerRow?.rank == 9)
        #expect(layout.gapBeforeViewer)
        #expect(layout.message == nil)
    }

    @Test func noGapRightBelowTheTop() {
        let entries = (1...5).map { entry($0, "u\($0)") } + [entry(6, "me")]
        let layout = RankingRowsLayout(board: board(entries), viewer: me, scope: .global, period: .week)
        #expect(layout.viewerRow?.rank == 6)
        #expect(!layout.gapBeforeViewer)
    }

    @Test func yourStandingFillsInWhenYouAreNotListed() {
        let entries = (1...5).map { entry($0, "u\($0)") }
        let standing = LeaderboardViewer(rank: 40, value: 10, toNext: nil, toTop: nil, rankChange: nil, neighbors: [])
        let layout = RankingRowsLayout(board: board(entries, viewer: standing), viewer: me, scope: .global, period: .week)
        #expect(layout.viewerRow?.rank == 40)
        #expect(layout.viewerRow?.user.id == "me")
    }

    @Test func aloneOnTheBoard() {
        let layout = RankingRowsLayout(board: board([entry(1, "me")]), viewer: me, scope: .global, period: .week)
        #expect(layout.message == .solo)
        let friends = RankingRowsLayout(board: board([entry(1, "me")]), viewer: me, scope: .friends, period: .week)
        #expect(friends.message == .emptyFriends)
    }

    @Test func nudgeNamesTheNextPlace() {
        let entries = [entry(1, "a", value: 7_200), entry(2, "me", value: 3_600)]
        let leaderboard = board(entries)
        #expect(rankingNudge(entry: entries[0], board: leaderboard, kind: .duration, scope: .global) == "You lead this ranking")
        #expect(rankingNudge(entry: entries[1], board: leaderboard, kind: .duration, scope: .global) == "60 min to reach #1")
    }

    @Test func nudgeFallsBackToTheTopOnGlobalBoards() {
        let mine = entry(30, "me", value: 10)
        let target = LeaderboardRankTarget(rank: 10, value: 25)
        let standing = LeaderboardViewer(rank: 30, value: 10, toNext: nil, toTop: target, rankChange: nil, neighbors: [])
        let leaderboard = board([entry(1, "a")], viewer: standing)
        #expect(rankingNudge(entry: mine, board: leaderboard, kind: .count, scope: .global) == "15 to reach the top 10")
        #expect(rankingNudge(entry: mine, board: leaderboard, kind: .count, scope: .friends) == nil)
    }
}
