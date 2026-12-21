import Foundation
import Testing
import HydraModel
@testable import LeaderboardsFeature

private func user(_ id: String) -> LeaderboardUser { LeaderboardUser(id: id, displayName: id, avatarUrl: nil, bannerUrl: nil) }
private func entry(_ rank: Int, _ id: String, value: Double = 0) -> LeaderboardEntry { LeaderboardEntry(rank: rank, value: value, user: user(id)) }

@Suite struct BoardLogicTests {
    @Test func durationAmountIsWholeMinutesWithAFloorOfOne() {
        #expect(LeaderboardValueKind.duration.amount(0) == 0)
        #expect(LeaderboardValueKind.duration.amount(5) == 1)
        #expect(LeaderboardValueKind.duration.amount(90) == 2)
        #expect(LeaderboardValueKind.count.amount(2.5) == 3)
    }

    @Test func playersMergeEntriesViewerAndNeighboursWithoutDuplicates() {
        let board = Leaderboard(
            entries: [entry(1, "a"), entry(2, "b")],
            viewer: LeaderboardViewer(rank: 7, value: 5, toNext: nil, toTop: nil, neighbors: [entry(6, "c"), entry(2, "b")]),
            total: 10, weekStart: nil, weekEnd: nil
        )
        let players = board.players(me: user("me"))
        #expect(players.map(\.user.id) == ["a", "b", "c", "me"])
        #expect(players.last?.rank == 7)
    }

    @Test func shownRowsKeepTheTopAndTheViewersSurroundings() {
        let entries = (1...30).map { entry($0, "p\($0)") }
        #expect(entries.shownRows(myRank: nil, extra: 0).count == 10)
        #expect(entries.shownRows(myRank: 2, extra: 0).count == 5)
        #expect(entries.shownRows(myRank: 20, extra: 0).map(\.rank) == [1, 2, 3, 19, 20, 21])
        #expect(entries.shownRows(myRank: nil, extra: 10).count == 20)
    }

    @Test func timelineCountsThoseBeyondTheReach() {
        let players = (1...12).map { entry($0, "p\($0)") }
        let line = timeline(players: players, mine: players[5], total: 50)
        #expect(line.ahead.map(\.rank) == [3, 4, 5])
        #expect(line.behind.map(\.rank) == [7, 8, 9])
        #expect(line.aheadCount == 2)
        #expect(line.behindCount == 41)
        #expect(line.aheadFaces.map(\.id) == ["p1", "p2"])
        #expect(line.behindFaces.map(\.id) == ["p10", "p11", "p12"])
    }

    @Test func standingRacesTheRivalAboveFirst() {
        let players = [entry(1, "a", value: 600), entry(2, "me", value: 300), entry(3, "c", value: 120)]
        let standing = Standing.make(rank: 2, total: 3, value: 300, players: players, kind: .duration)
        #expect(standing.race?.rival.id == "a")
        #expect(standing.race?.gap == 5)
        #expect(standing.race?.leading == false)
        let first = Standing.make(rank: 1, total: 3, value: 600, players: players, kind: .duration)
        #expect(first.race?.rival.id == "me")
        #expect(first.race?.leading == true)
    }

    @Test func tiedAndTopPercent() {
        let players = [entry(9, "a", value: 60), entry(10, "me", value: 60)]
        let standing = Standing.make(rank: 10, total: 100, value: 60, players: players, kind: .duration)
        #expect(standing.tied)
        // BoardLogic.kt:110-113: only a tied global standing shows a percentage.
        #expect(standing.topPercent(scope: .global) == 10)
        #expect(standing.topPercent(scope: .friends) == nil)
        let tie = Race(rival: user("a"), gap: 0, leading: false)
        #expect(Standing(rank: 3, total: 100, amount: 5, race: tie).topPercent(scope: .global) == nil)
        #expect(Standing(rank: 80, total: 100, amount: 5, race: tie).topPercent(scope: .global) == nil)
        #expect(Standing(rank: 10, total: nil, amount: 5, race: tie).topPercent(scope: .global) == nil)
        #expect(Standing(rank: 10, total: 9, amount: 5, race: tie).topPercent(scope: .global) == nil)
        // Not tied (or nobody to race): the place number, not a percentage.
        #expect(Standing(rank: 10, total: 100, amount: 5, race: nil).topPercent(scope: .global) == nil)
        #expect(Standing(rank: 10, total: 100, amount: 5, race: Race(rival: user("a"), gap: 3, leading: false)).topPercent(scope: .global) == nil)
    }

    @Test func closestSkipsGlobalTiesAndPicksTheSmallestDistance() {
        let near = Standing(rank: 2, total: 9, amount: 5, race: Race(rival: user("a"), gap: 1, leading: false))
        let far = Standing(rank: 3, total: 9, amount: 5, race: Race(rival: user("b"), gap: 4, leading: false))
        let tied = Standing(rank: 4, total: 9, amount: 5, race: Race(rival: user("c"), gap: 0, leading: false))
        let all: [(key: String, standing: Standing?)] = [("far", far), ("tied", tied), ("none", nil), ("near", near)]
        #expect(closest(all, scope: .global) { _, race in Double(race.gap) } == "near")
        #expect(closest(all, scope: .friends) { _, race in Double(race.gap) } == "tied")
    }

    @Test func weekRangeFallsBackToTheCurrentUTCWeek() {
        // 2025-12-17 is a Wednesday; the week starts Monday the 15th.
        let wednesday = Date(timeIntervalSince1970: 1_765_972_800)
        let range = weekRange([Leaderboard](), now: wednesday)
        #expect(range.start == Date(timeIntervalSince1970: 1_765_756_800))
        #expect(range.end.timeIntervalSince(range.start) == 7 * 86_400)
        let given = Leaderboard(entries: [], viewer: nil, total: 0, weekStart: Date(timeIntervalSince1970: 100), weekEnd: Date(timeIntervalSince1970: 200))
        #expect(weekRange([given], now: wednesday) == WeekRange(start: Date(timeIntervalSince1970: 100), end: Date(timeIntervalSince1970: 200)))
    }

    @Test func weekRolloverBacksOff() {
        var rollover = WeekRollover()
        let end = Date(timeIntervalSince1970: 1_000)
        let t0 = end
        let first = rollover.shouldRetry(weekEnd: end, now: t0)
        let tooSoon = rollover.shouldRetry(weekEnd: end, now: t0.addingTimeInterval(10))
        let second = rollover.shouldRetry(weekEnd: end, now: t0.addingTimeInterval(31))
        let afterBackoff = rollover.shouldRetry(weekEnd: end, now: t0.addingTimeInterval(31 + 59))
        #expect(first && !tooSoon && second && !afterBackoff)
    }

    @Test func textFormats() {
        #expect(durationText(45) == "45 min")
        #expect(durationText(120) == "2 h")
        #expect(durationText(1_505) == "25\u{00A0}h 5\u{00A0}min")
        #expect(countdown(until: Date(timeIntervalSince1970: 100_000), from: Date(timeIntervalSince1970: 0)) == "1 d 3 h")
        #expect(countdown(until: Date(timeIntervalSince1970: 3_900), from: Date(timeIntervalSince1970: 0)) == "1\u{00A0}h 5\u{00A0}min")
        #expect(countdown(until: Date(timeIntervalSince1970: 0), from: Date(timeIntervalSince1970: 50)) == "0 min")
        #expect(daysText(1) == "1 day")
        // LeaderboardsScreen.kt: DateIntervalFormat "MMMd", in the language's own order.
        let british = Locale(identifier: "en_GB")
        let week = WeekRange(start: Date(timeIntervalSince1970: 1_765_756_800), end: Date(timeIntervalSince1970: 1_766_361_600))
        #expect(weekDates(week, locale: british) == "15\u{2009}–\u{2009}21 Dec")
        let straddling = WeekRange(start: Date(timeIntervalSince1970: 1_766_966_400), end: Date(timeIntervalSince1970: 1_767_571_200))
        #expect(weekDates(straddling, locale: british) == "29 Dec 2025\u{2009}–\u{2009}4 Jan 2026")
        #expect(unrankedText(LeaderboardMetric.achievements, nobodyYet: true) == "Nobody has one yet")
    }

    @Test func heatmapHelpers() {
        #expect([0, 1, 3_599, 3_600, 10_799, 10_800].map { heatLevel(Int64($0)) } == [0, 1, 1, 2, 2, 3])
        let weeks = [(2025, 11, 24), (2025, 12, 1), (2025, 12, 8), (2025, 12, 15)].map { LocalDate(year: $0.0, month: $0.1, day: $0.2) }
        #expect(monthLabelColumns(weeks) == [1])
        let today = LocalDate(year: 2025, month: 12, day: 15)
        #expect(selectedDayText(date: today, today: today, day: nil) == "Today · Didn't play")
        let played = PlayDay(date: LocalDate(year: 2025, month: 12, day: 14), seconds: 5_400, games: ["A", "B"])
        #expect(selectedDayText(date: played.date, today: today, day: played) == "Yesterday · 1\u{00A0}h 30\u{00A0}min · A, B")
        // LeaderboardStats.kt:336: the language's best pattern for "EEEMMMd", so en_US reads "Fri, Dec 12".
        let older = PlayDay(date: LocalDate(year: 2025, month: 12, day: 12), seconds: 30, games: [])
        #expect(selectedDayText(date: older.date, today: today, day: older, locale: Locale(identifier: "en_US")) == "Fri, Dec 12 · 1 min")
    }

    @Test func weekDatesUseTheLanguagesIntervalFormat() {
        let start = Date(timeIntervalSince1970: 1_767_571_200)
        let range = WeekRange(start: start, end: start.addingTimeInterval(7 * 86_400))
        #expect(weekDates(range, locale: Locale(identifier: "en_US")) == "Jan 5\u{2009}–\u{2009}11")
        #expect(weekDates(range, locale: Locale(identifier: "ru")).contains("янв"))
    }
}
