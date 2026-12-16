import XCTest

/// Home, the default tab, on the fakes: the featured Witcher hero, recently played (Witcher,
/// Elden Ring, Hades, Super Metroid) and the catalogue.
final class HomeUITests: HydraUITestCase {
    @MainActor
    private func recentWitcher(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["90h, The Witcher 3: Wild Hunt"]
    }

    @MainActor
    private func openHome() -> XCUIApplication {
        let app = launch()
        XCTAssertTrue(recentWitcher(app).waitForExistence(timeout: timeout), "Home's recently played never showed")
        // Covers and the hero load from the network: give them a moment so the screen is worth comparing.
        Flow.pause(2)
        return app
    }

    @MainActor
    func testSearchButtonOpensSearch() {
        let app = openHome()
        app.buttons["Search games"].tap()
        XCTAssertTrue(app.searchFields["Search the catalogue"].waitForExistence(timeout: timeout), "Search didn't open")
        snapshot(app, "home-search")
    }

    @MainActor
    func testAvatarOpensYourProfile() {
        let app = openHome()
        app.buttons["Your profile"].tap()
        XCTAssertTrue(app.navigationBars["Player One"].waitForExistence(timeout: timeout), "Your profile didn't open")
        XCTAssertTrue(app.buttons["Edit profile"].waitForExistence(timeout: timeout), "The profile opened isn't yours")
        snapshot(app, "home-avatar-profile")
    }

    @MainActor
    func testPushGameAndBackKeepsHomeDrawn() {
        let app = openHome()
        let before = Flow.inkRatio(app)
        snapshot(app, "home-before-push")

        recentWitcher(app).tap()
        let back = app.navigationBars.buttons["BackButton"]
        XCTAssertTrue(back.waitForExistence(timeout: timeout), "The game page didn't push")
        Flow.pause(1.5)
        snapshot(app, "home-game-pushed")
        back.tap()

        XCTAssertTrue(Flow.until { recentWitcher(app).exists && recentWitcher(app).isHittable }, "Back on Home, the recently played cards are gone")
        XCTAssertTrue(app.buttons["Search games"].isHittable, "Back on Home, the top bar is gone")
        Flow.pause(1.5)
        let after = Flow.inkRatio(app)
        snapshot(app, "home-after-back")
        XCTAssertGreaterThan(after, before * 0.6, "Home drew much less after coming back (ink \(after) vs \(before) before the push)")
        XCTAssertGreaterThan(after, 0.05, "Home looks blank after coming back (ink \(after))")
    }

    @MainActor
    func testPullDownSettlesBackWithHomeIntact() {
        // Android's Home has no pull to refresh (no PullToRefresh in feature/home); a pull must
        // only bounce, leaving the hero and rows where they were.
        let app = openHome()
        let hero = Flow.labelled(app.buttons, beginsWith: "The Witcher 3: Wild Hunt, Hunt monsters")
        hero.waitOrFail(timeout, "No featured hero")
        let restingY = recentWitcher(app).frame.minY
        Flow.drag(app, from: CGVector(dx: 0.5, dy: 0.3), to: CGVector(dx: 0.5, dy: 0.8), hold: 0.1)
        Flow.pause(1.5)
        XCTAssertTrue(Flow.until(5) { abs(recentWitcher(app).frame.minY - restingY) < 2 }, "Home didn't settle back after the pull (\(recentWitcher(app).frame.minY) vs \(restingY))")
        XCTAssertTrue(hero.isHittable, "The hero is gone after the pull")
        XCTAssertGreaterThan(Flow.inkRatio(app), 0.05, "Home looks blank after the pull")
        snapshot(app, "home-after-pull")
    }
}
