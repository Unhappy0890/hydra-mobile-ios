import Foundation
import Testing
import HydraData
import HydraModel
import HydraUI
@testable import GameFeature

@Suite struct ArtworkAccentTests {
    @Test func greyArtworkKeepsTheDefault() {
        #expect(ArtworkAccent.normalise(RGB(128, 128, 128)) == nil)
        #expect(ArtworkAccent.normalise(RGB(120, 128, 130)) == nil)
    }

    @Test func vibrantArtworkBecomesAReadableMidTone() throws {
        for source in [RGB(255, 0, 0), RGB(20, 200, 60), RGB(30, 60, 220), RGB(250, 210, 20), RGB(160, 40, 200)] {
            let accent = try #require(ArtworkAccent.normalise(source))
            let hsl = ArtworkAccent.toHSL(accent.container)
            #expect(hsl.lightness <= 0.56, "\(source)")
            #expect(hsl.saturation >= 0.44, "\(source)")
            let text = accent.darkContent ? RGB.darkText : RGB.white
            #expect(ArtworkAccent.contrast(text, accent.container) >= ArtworkAccent.minContrast, "\(source)")
        }
    }

    @Test func hueSurvives() throws {
        let accent = try #require(ArtworkAccent.normalise(RGB(30, 60, 220)))
        let before = ArtworkAccent.toHSL(RGB(30, 60, 220)).hue
        let after = ArtworkAccent.toHSL(accent.container).hue
        #expect(abs(before - after) < 3)
    }

    @Test func hslMatchesColorUtils() {
        let red = ArtworkAccent.toHSL(RGB(255, 0, 0))
        #expect(red.hue == 0 && red.saturation == 1 && red.lightness == 0.5)
        #expect(ArtworkAccent.fromHSL(ArtworkAccent.HSL(hue: 120, saturation: 1, lightness: 0.25)) == RGB(0, 128, 0))
        #expect(ArtworkAccent.fromHSL(ArtworkAccent.toHSL(RGB(18, 52, 86))) == RGB(18, 52, 86))
    }

    @Test func contrastIsWCAG() {
        #expect(abs(ArtworkAccent.contrast(.white, RGB(0, 0, 0)) - 21) < 0.01)
        #expect(ArtworkAccent.contrast(.white, .white) == 1)
    }

    @Test func paletteFindsTheVibrantColour() {
        // Mostly dark grey with a band of strong blue: the blue is the accent's source.
        var pixels: [UInt8] = []
        for index in 0..<(64 * 64) {
            let blue = index % 64 < 20
            pixels += blue ? [30, 80, 230, 255] : [40, 40, 40, 255]
        }
        let source = ArtworkPalette.accentSource(rgba: pixels)
        #expect(source.map { $0.blue > $0.red && $0.blue > 150 } == true)
    }

    @Test func paletteSkipsNearBlackAndWhite() {
        let white: [UInt8] = [255, 255, 255, 255]
        let black: [UInt8] = [0, 0, 0, 255]
        let pixels = Array(repeating: white, count: 16).flatMap { $0 } + Array(repeating: black, count: 16).flatMap { $0 }
        #expect(ArtworkPalette.accentSource(rgba: pixels) == nil)
    }
}

@Suite struct GameRoutesTests {
    @Test func browseKeepsFiftyEitherSide() {
        let keys = (0..<200).map(String.init)
        #expect(GameRoutes.around(keys, key: "100") == Array(keys[50...150]))
        #expect(GameRoutes.around(keys, key: "3") == Array(keys[0...53]))
        #expect(GameRoutes.around(keys, key: "missing").isEmpty)
    }

    @Test func screenshotRouteCarriesTheShownScreenshots() {
        let refs = [ScreenshotRef(ownerId: "o", screenshotId: "1"), ScreenshotRef(ownerId: "o", screenshotId: "2")]
        #expect(GameRoutes.screenshot(refs[1], browse: refs) == .screenshot(ownerId: "o", screenshotId: "2", browse: ["o/1", "o/2"]))
    }

    @Test func leaderboardRouteDropsABlankCover() {
        let route = GameRoutes.leaderboard(gameId: "steam:1", title: "Game", coverUrl: "", period: .allTime, scope: .friends, metricId: "streak")
        #expect(route == .leaderboard(period: LeaderboardPeriod.allTime.apiValue, scope: LeaderboardScope.friends.apiValue, metricId: "streak", gameId: "steam:1", title: "Game", coverURL: nil))
    }
}

@Suite struct GameSectionRulesTests {
    private func achievement(_ id: String, hidden: Bool = false, unlockedAt: Int64? = nil) -> Achievement {
        Achievement(id: id, name: id, description: nil, iconUrl: "", lockedIconUrl: nil, points: nil, unlockedAt: unlockedAt, hidden: hidden)
    }

    @Test func previewHidesSpoilersAndPutsLatestUnlocksFirst() {
        let achievements = [
            achievement("a", unlockedAt: 10),
            achievement("secret", hidden: true),
            achievement("b"),
            achievement("c", unlockedAt: 30),
            achievement("d", unlockedAt: 20),
            achievement("e"),
        ]
        #expect(achievementsPreview(achievements, inLibrary: true, showHidden: false).map(\.id) == ["c", "d", "a", "b"])
        #expect(achievementsPreview(achievements, inLibrary: false, showHidden: false).map(\.id) == ["a", "b", "c", "d"])
        #expect(achievementsPreview(achievements, inLibrary: false, showHidden: true).map(\.id) == ["a", "secret", "b", "c"])
    }

    @Test func detailRowsSkipBlanks() {
        var game = FakeData.witcher
        game.publisher = "  "
        game.platform = nil
        let rows = detailRows(game: game, regions: [.usa, .japan])
        #expect(rows.map(\.label) == ["Regions", "Developer", "Release date"])
        #expect(rows.first?.value == "USA, Japan")
    }

    @Test func lastPlayedCountsCalendarDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let now: Int64 = 1_765_800_000_000 // 2025-12-15 12:00 UTC
        let hour: Int64 = 3_600_000
        #expect(lastPlayedDay(now - hour, now: now, calendar: calendar) == "Today")
        #expect(lastPlayedDay(now - 14 * hour, now: now, calendar: calendar) == "Yesterday")
        #expect(lastPlayedDay(now - 72 * hour, now: now, calendar: calendar) == "3 days ago")
        #expect(lastPlayedDay(now - 30 * 24 * hour, now: now, calendar: calendar, locale: Locale(identifier: "en_US")) == "Nov 15, 2025")
    }

    @Test func fixturesReshapeTheGame() {
        let details = FakeData.details(for: FakeData.witcher)
        #expect(GameDebugFixture.full.details(details).media.first?.type == .video)
        #expect(GameDebugFixture.bare.details(details).reviews.isEmpty)
        #expect(GameDebugFixture.mature.details(details).game.isAdultOnly)
        #expect(GameDebugFixture.classic.details(details).game.shop == LibraryGame.classicsShop)
    }
}
