import CoreGraphics
import Foundation
import Testing
import HydraData
import HydraModel
@testable import HomeFeature

@Suite struct HomeCopyTests {
    @Test func catalogueSubtitleIsTwoGenresAndTheYear() {
        let game = Game(id: "steam:1", title: "A", coverUrl: "", genres: ["Action", "Adventure", "RPG"], releaseYear: 2025)
        #expect(catalogueSubtitle(game) == "Action · Adventure · 2025")
    }

    @Test func catalogueSubtitleSkipsWhatIsMissing() {
        #expect(catalogueSubtitle(Game(id: "steam:1", title: "A", coverUrl: "", genres: ["Puzzle"])) == "Puzzle")
        #expect(catalogueSubtitle(Game(id: "steam:1", title: "A", coverUrl: "", releaseYear: 1994)) == "1994")
        #expect(catalogueSubtitle(Game(id: "steam:1", title: "A", coverUrl: "")).isEmpty)
    }

    @Test func featuredCaptionIsTheDescription() {
        #expect(featuredCaption(FakeData.witcher) == "Hunt monsters for coin across a war-torn continent.")
    }

    @Test func featuredCaptionFallsBackToDeveloperAndGenre() {
        var game = FakeData.hades
        game.description = "  \n"
        #expect(featuredCaption(game) == "Supergiant Games · Roguelike")
        game.developer = nil
        #expect(featuredCaption(game) == "Roguelike")
        game.genres = []
        #expect(featuredCaption(game).isEmpty)
    }

    @Test func highResHeroAsksForSteamsTwoTimesArtwork() {
        let hero = "https://shared.steamstatic.com/store_item_assets/steam/apps/292030/library_hero.jpg"
        #expect(highResHero(hero) == "https://shared.steamstatic.com/store_item_assets/steam/apps/292030/library_hero_2x.jpg")
        #expect(highResHero("https://cdn.example.com/hero.jpg") == "https://cdn.example.com/hero.jpg")
        #expect(highResHero("library_hero.jpg") == "library_hero.jpg")
        #expect(highResHero(nil) == nil)
    }

    @Test func cardStatsReadGroupedPlayersAndOneDecimalRating() {
        let values = cardStatValues(GameStats(activePlayers: 12_345, rating: 4.25, reviewCount: 3), locale: Locale(identifier: "en_US"))
        #expect(values.players == "12,345")
        #expect(values.rating == "4.3")
    }

    @Test func cardStatsAreUnknownUntilTheyLoadOrWithoutARating() {
        let loading = cardStatValues(nil)
        #expect(loading.players == "…")
        #expect(loading.rating == "…")
        let unrated = cardStatValues(GameStats(activePlayers: 0, rating: nil, reviewCount: 0), locale: Locale(identifier: "en_US"))
        #expect(unrated.players == "0")
        #expect(unrated.rating == "…")
        #expect(cardStatValues(GameStats(activePlayers: 5, rating: 0, reviewCount: 0)).rating == "…")
    }

    @Test func theBellSaysHowManyAreUnread() {
        #expect(notificationsLabel(unread: 0) == "Notifications")
        #expect(notificationsLabel(unread: 1) == "Notifications, 1 unread")
        #expect(notificationsLabel(unread: 140) == "Notifications, 140 unread")
    }

    @Test func profileRouteCarriesWhatIsKnown() {
        let user = UserSummary(id: "u-1", displayName: "Ana", avatarUrl: "https://cdn.example.com/a.png", isCloudSubscriber: true)
        #expect(profileRoute(user) == .profile(
            userId: "u-1", displayName: "Ana", avatarURL: URL(string: "https://cdn.example.com/a.png"), isCloudSubscriber: true
        ))
    }
}

@Suite struct HeroCameraTests {
    @Test func theCameraGoesThereAndBackEveryFourMinutes() {
        #expect(HeroCamera.progress(elapsed: 0) == 0)
        #expect(abs(HeroCamera.progress(elapsed: 60) - 0.5) < 1e-6)
        #expect(HeroCamera.progress(elapsed: 120) == 1)
        #expect(abs(HeroCamera.progress(elapsed: 180) - 0.5) < 1e-6)
        #expect(abs(HeroCamera.progress(elapsed: 240)) < 1e-9)
        // Eased: slow at the ends.
        #expect(HeroCamera.progress(elapsed: 12) < 0.1)
    }

    @Test func atRestTheArtworkHoldsItsRightSideInTheMiddle() {
        let camera = HeroCamera.artwork(progress: 0, tilt: .zero, viewportWidth: 400, imageWidth: 1600)
        #expect(camera.scale == 1.08)
        #expect(camera.rotationY == -2.5)
        #expect(abs(camera.translationX - -(0.68 - 0.5) * 1600 * 1.08) < 1e-9)
        #expect(camera.translationY == 0)
    }

    @Test func atTheEndOfALegTheCameraHasZoomedRisenAndSwung() {
        let camera = HeroCamera.artwork(progress: 1, tilt: .zero, viewportWidth: 400, imageWidth: 1600)
        #expect(abs(camera.scale - 1.16) < 1e-9)
        #expect(camera.rotationY == 2.5)
        #expect(abs(camera.translationX - -(0.42 - 0.5) * 1600 * 1.16) < 1e-9)
        #expect(camera.translationY == -12)
    }

    @Test func narrowArtworkIsScaledToCoverWithRoomToTilt() {
        // Artwork narrower than the screen: scaled up to the screen plus the tilt on both sides,
        // and centred, since no other focus keeps it covering the screen.
        let camera = HeroCamera.artwork(progress: 0, tilt: .zero, viewportWidth: 400, imageWidth: 300)
        #expect(abs(camera.scale - 428.0 / 300) < 1e-9)
        #expect(abs(camera.translationX) < 1e-9)
    }

    @Test func tiltingShiftsTheArtworkAgainstTheTilt() {
        let still = HeroCamera.artwork(progress: 0, tilt: .zero, viewportWidth: 400, imageWidth: 1600)
        let tilted = HeroCamera.artwork(progress: 0, tilt: CGPoint(x: 1, y: -1), viewportWidth: 400, imageWidth: 1600)
        #expect(abs(tilted.translationX - (still.translationX - 14)) < 1e-9)
        #expect(abs(tilted.translationY - (still.translationY + 10)) < 1e-9)
    }

    @Test func theLogoDriftsWithTheCameraAndLeansWithTheTilt() {
        #expect(HeroCamera.logoOffset(progress: 0, tilt: .zero) == CGSize(width: -4, height: 0))
        #expect(HeroCamera.logoOffset(progress: 1, tilt: CGPoint(x: 1, y: 1)) == CGSize(width: 9, height: 4))
    }

    @Test func theClockOnlyRunsWhileTheHeroMoves() {
        let start = Date(timeIntervalSince1970: 1_000)
        var clock = HeroClock()
        #expect(clock.elapsed(at: start) == 0)
        clock.setRunning(true, at: start)
        #expect(clock.elapsed(at: start.addingTimeInterval(10)) == 10)
        clock.setRunning(false, at: start.addingTimeInterval(10))
        #expect(clock.elapsed(at: start.addingTimeInterval(500)) == 10)
        clock.setRunning(true, at: start.addingTimeInterval(500))
        clock.setRunning(true, at: start.addingTimeInterval(505))
        #expect(clock.elapsed(at: start.addingTimeInterval(510)) == 20)
    }
}

@Suite struct TiltFilterTests {
    @Test func holdingStillReadsNeutral() {
        var filter = TiltFilter()
        for _ in 0..<20 {
            #expect(filter.update(pitch: 0.8, roll: -0.3) == .zero)
        }
    }

    @Test func tiltingEasesTowardsTheNewAngle() {
        var filter = TiltFilter()
        _ = filter.update(pitch: 0, roll: 0)
        let first = filter.update(pitch: 0, roll: 0.35)
        // The rest angle moved 2% of the way; the output 15% of the way to the target.
        let target = (0.35 - 0.35 * 0.02) / 0.35
        #expect(abs(first.x - target * 0.15) < 1e-9)
        #expect(first.y == 0)
    }

    @Test func farTiltsClampToFullStrength() {
        var filter = TiltFilter()
        _ = filter.update(pitch: 0, roll: 0)
        var last = CGPoint.zero
        for _ in 0..<30 { last = filter.update(pitch: -2, roll: 2) }
        #expect(last.x <= 1 && last.x > 0.9)
        #expect(last.y >= -1 && last.y < -0.9)
    }

    @Test func coreMotionAnglesReadAsAndroidsGetOrientation() {
        // Top edge lifting: Core Motion's pitch grows, Android's falls.
        #expect(TiltFilter.androidAngles(pitch: 0.2, roll: 0).pitch == -0.2)
        // Right edge dipping: both rolls grow, so the artwork shifts the same way on both.
        #expect(TiltFilter.androidAngles(pitch: 0, roll: 0.2).roll == 0.2)
    }

    @Test func dippingTheRightEdgeMovesTheArtworkLeftAndTheLogoRight() {
        var filter = TiltFilter()
        let rest = TiltFilter.androidAngles(pitch: 0.8, roll: 0)
        _ = filter.update(pitch: rest.pitch, roll: rest.roll)
        let dipped = TiltFilter.androidAngles(pitch: 0.8, roll: 0.2)
        let tilt = filter.update(pitch: dipped.pitch, roll: dipped.roll)
        #expect(tilt.x > 0)
        let still = HeroCamera.artwork(progress: 0, tilt: .zero, viewportWidth: 400, imageWidth: 1600)
        #expect(HeroCamera.artwork(progress: 0, tilt: tilt, viewportWidth: 400, imageWidth: 1600).translationX < still.translationX)
        #expect(HeroCamera.logoOffset(progress: 0, tilt: tilt).width > HeroCamera.logoOffset(progress: 0, tilt: .zero).width)
    }

    @Test func aNewGripSettlesBackToNeutral() {
        var filter = TiltFilter()
        _ = filter.update(pitch: 0, roll: 0)
        var last = CGPoint.zero
        for _ in 0..<2_000 { last = filter.update(pitch: 0.2, roll: 0.2) }
        #expect(abs(last.x) < 0.01)
        #expect(abs(last.y) < 0.01)
    }
}
