import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

@Suite struct NetworkLeaderboardsRepositoryTests {
    private let fixture = MediaFixture(features: [FeatureFlags.globalLeaderboards, FeatureFlags.leaderboardReports])

    private func repository(signedIn: Bool = true) -> NetworkLeaderboardsRepository {
        NetworkLeaderboardsRepository(
            api: fixture.server.api, session: signedIn ? fixture.session : TestSession(signedIn: false),
            account: fixture.account, featureFlags: fixture.flags
        )
    }

    @Test func featuresCombineTheFlags() async throws {
        let repository = repository()
        try await waitUntil { repository.currentFeatures == LeaderboardFeatures(known: true, enabled: true, extended: false, reports: true) }
    }

    @Test func viewerShowsTheBannerOnlyForSubscribers() async throws {
        let user = try #require(try await repository().viewer())
        #expect(user.id == "Me000001")
        #expect(user.bannerUrl == "https://cdn/me-bg.png")

        let free = MediaFixture(me: #"{"id":"F","displayName":"F","backgroundImageUrl":"https://b"}"#)
        let other = NetworkLeaderboardsRepository(api: free.server.api, session: free.session, account: free.account, featureFlags: free.flags)
        #expect(try await other.viewer()?.bannerUrl == nil)
    }

    private static let bundle = #"""
    {"metrics":[{"id":"playtime","label":"Playtime","valueType":"duration"},{"id":"playtime","label":"dup"},
                {"id":"streak"},{"id":"games","label":" ","valueType":"count"}],
     "boards":{"playtime":{"total":50,"weekStart":"2024-05-01T00:00:00Z",
       "entries":[{"rank":2,"value":5,"user":{"id":"B"},"previousRank":4},
                  {"rank":1,"value":9,"user":{"id":"A","displayName":"Ann"}},
                  {"rank":3,"value":1,"user":{"id":"A"}},{"rank":0,"value":1,"user":{"id":"Z"}},
                  {"rank":4,"value":-1,"user":{"id":"Y"}},{"rank":5,"value":1,"user":{"id":" "}}],
       "viewer":{"rank":7,"value":3,"previousRank":5,"toNext":{"rank":6,"value":4},"neighbors":[{"rank":6,"value":4,"user":{"id":"N"}}]}}}}
    """#

    @Test func globalBoardsMapMetricsAndEntries() async throws {
        fixture.server.on("/leaderboards", json: Self.bundle)
        let bundle = try await repository().globalBoards(period: .week, scope: .friends)

        #expect(bundle.metrics == [
            LeaderboardMetric(id: "playtime", label: "Playtime", kind: .duration),
            LeaderboardMetric(id: "streak", label: "streak", kind: .days),
            LeaderboardMetric(id: "games", label: "games", kind: .count),
        ])
        let board = try #require(bundle.boards["playtime"])
        #expect(board.entries.map(\.user.id) == ["A", "B"])
        #expect(board.entries[1].rankChange == 2)
        #expect(board.entries[0].rankChange == nil)
        #expect(board.total == 50)
        #expect(board.weekStart == Date(timeIntervalSince1970: 1_714_521_600))
        let viewer = try #require(board.viewer)
        #expect(viewer.rank == 7)
        #expect(viewer.rankChange == -2)
        #expect(viewer.toNext == LeaderboardRankTarget(rank: 6, value: 4))
        #expect(viewer.neighbors.count == 1)
        let request = try #require(fixture.server.requests(path: "/leaderboards").first)
        #expect(request.query("window") == "week")
        #expect(request.query("scope") == "friends")
        #expect(request.query("take") == "100")
        #expect(request.query("neighbors") == "3")
    }

    @Test func signedOutAlwaysAsksForGlobal() async throws {
        fixture.server.on("/leaderboards", json: "{}")
        _ = try await repository(signedIn: false).globalBoards(period: .allTime, scope: .friends)
        #expect(fixture.server.requests(path: "/leaderboards").first?.query("scope") == "global")
    }

    @Test func forbiddenMeansUnavailable() async throws {
        fixture.server.on("/leaderboards", status: 403, json: "{}")
        await #expect(throws: LeaderboardUnavailableError.self) {
            try await repository().globalBoards(period: .week, scope: .global)
        }
    }

    @Test func gameBoardsSkipShopsWithoutBoards() async throws {
        fixture.server.on("/games/steam/10/leaderboards", json: "{}")
        let repository = repository()
        let none = try await repository.gameBoards(gameId: "gog:1", period: .week, scope: .global, take: 10)
        #expect(none.metrics.isEmpty && none.boards.isEmpty)
        _ = try await repository.gameBoards(gameId: "steam:10", period: .allTime, scope: .global, take: 10)
        let request = try #require(fixture.server.requests(path: "/games/steam/10/leaderboards").first)
        #expect(request.query("range") == "all")
        #expect(request.query("take") == "10")
    }

    @Test func myGamesDropsUnrankedAndDuplicates() async throws {
        fixture.server.on("/leaderboards/me/games", json: #"""
        {"games":[{"shop":"steam","objectId":"1","title":"A","rank":3,"total":2,"value":5},
                  {"shop":"steam","objectId":"1","title":"dup","rank":1},
                  {"shop":"steam","objectId":"2","rank":0},{"shop":"steam","objectId":" ","rank":1},
                  {"shop":"epic","objectId":"3","rank":2,"total":9,"leader":{"id":"L"}}]}
        """#)
        let games = try await repository().myGames(period: .week, scope: .global)
        #expect(games.map(\.gameId) == ["steam:1", "epic:3"])
        #expect(games[0].total == nil)
        #expect(games[1].total == 9)
        #expect(games[1].leader?.id == "L")
    }

    @Test func playActivityParsesDatesAndSkipsBadOnes() async throws {
        fixture.server.on("/users/me/play-activity", json: #"""
        {"currentStreak":2,"bestStreak":5,"playedToday":true,
         "days":[{"date":"2024-05-01T00:00:00Z","seconds":60,"games":["g"]},{"date":"bad"},{"date":"2024-02-30"}]}
        """#)
        let activity = try await repository().playActivity()
        #expect(activity.days == [PlayDay(date: LocalDate(year: 2024, month: 5, day: 1), seconds: 60, games: ["g"])])
        #expect(activity.playedToday)
        #expect(fixture.server.requests(path: "/users/me/play-activity").first?.query("weeks") == "53")
    }

    @Test func friendStreaks() async throws {
        fixture.server.on("/users/me/friends/streaks", json: #"{"friends":[{"user":{"id":"F","displayName":"Fay"},"days":3,"active":true}]}"#)
        let streaks = try await repository().friendStreaks()
        #expect(streaks == [FriendStreak(user: LeaderboardUser(id: "F", displayName: "Fay", avatarUrl: nil, bannerUrl: nil), days: 3, bestDays: 0, active: true, online: false)])
    }

    @Test func reportResults() async throws {
        let entry = LeaderboardEntry(rank: 4, value: 12, user: LeaderboardUser(id: "U1", displayName: "U", avatarUrl: nil, bannerUrl: nil))
        let context = LeaderboardReportContext(metric: "playtime", period: .week, scope: .global, gameId: "steam:10")
        let repository = repository()
        fixture.server.on("/users/U1/report", method: "POST", json: "{}")
        #expect(try await repository.report(entry: entry, context: context, description: "  ") == .sent)
        let body = try #require(fixture.server.requests(method: "POST", path: "/users/U1/report").first?.json)
        #expect(body["reason"] as? String == "cheating")
        #expect(body["description"] == nil)
        let sent = try #require(body["context"] as? [String: Any])
        #expect(sent["shop"] as? String == "steam" && sent["objectId"] as? String == "10" && sent["window"] as? String == "week")

        fixture.server.on("/users/U2/report", method: "POST", status: 429, json: "{}")
        let other = LeaderboardEntry(rank: 1, value: 1, user: LeaderboardUser(id: "U2", displayName: "", avatarUrl: nil, bannerUrl: nil))
        #expect(try await repository.report(entry: other, context: context, description: "x") == .rateLimited)
        let missing = LeaderboardEntry(rank: 1, value: 1, user: LeaderboardUser(id: "U3", displayName: "", avatarUrl: nil, bannerUrl: nil))
        #expect(try await repository.report(entry: missing, context: context, description: "x") == .failed)
    }
}
