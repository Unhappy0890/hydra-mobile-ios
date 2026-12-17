import XCTest

/// iOS ends Hydra while it's in the background; the next launch shows each tab's stack as it was
/// left, every screen with its own saved state (Android rebuilds its back stack and each screen's
/// `SavedStateHandle`). `-HydraRestore YES` lets a fake run restore.
final class RestorationUITests: HydraUITestCase {
    @MainActor
    func testPushedScreensComeBackWithTheirStateAfterTheAppIsEnded() {
        // `tab.home` starts on Home with nothing restored, whatever an earlier run left.
        let app = launch(route: "tab.home", extra: ["-HydraRestore", "YES"])
        app.buttons["Search games"].waitOrFail(timeout, "Home's search button didn't show").tap()
        let field = app.searchFields["Search the catalogue"].waitOrFail(timeout, "Search didn't open")
        field.typeText("witcher\n")
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Witcher'")).firstMatch
        result.waitOrFail(timeout, "No Witcher result").tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: timeout), "The game page didn't open")
        snapshot(app, "restore-before")

        // In the background first: a run killed in the foreground never saves its scene state.
        XCUIDevice.shared.press(.home)
        sleep(3)
        app.terminate()

        app.launchArguments = ["-HydraFakes", "YES", "-HydraRestore", "YES"]
        app.launch()
        XCTAssertTrue(app.tabBar.waitForExistence(timeout: timeout), "The tabs didn't show")
        XCTAssertFalse(app.searchFields["Search the catalogue"].exists, "The game page should be on top")
        XCTAssertTrue(app.buttons["Search games"].exists == false, "Home's root shouldn't show")
        snapshot(app, "restore-game")

        // Back to the search under it: its submitted query came back too.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let restored = app.searchFields["Search the catalogue"].waitOrFail(timeout, "Search wasn't under the game page")
        XCTAssertEqual(restored.value as? String, "witcher")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Witcher'")).firstMatch.exists, "The results didn't come back")
        snapshot(app, "restore-search")
    }
}
