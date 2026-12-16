import XCTest

/// Settings on the fakes: the tab root, the Privacy page (`-HydraRoute settings.privacy`) and the
/// blocked list (`-HydraRoute blockedUsers`, Vera: the fakes' social graph blocks her).
final class SettingsUITests: HydraUITestCase {
    @MainActor
    func testChoiceMenuPicksAValueAndShowsIt() {
        let app = launch(route: "settings.privacy")
        let row = app.buttons["Profile visibility"]
        row.waitOrFail(timeout, "No Profile visibility row")
        XCTAssertEqual(row.value as? String, "Public")
        row.tap()
        guard let privateChoice = Flow.hittable(app.buttons.matching(Flow.predicate("label == %@", "Private")), timeout: 5) else {
            snapshot(app, "settings-choice-menu-missing")
            return XCTFail("The Profile visibility menu didn't open with its choices")
        }
        XCTAssertNotNil(Flow.hittable(app.buttons.matching(Flow.predicate("label == %@", "Friends only")), timeout: 1), "The menu has no Friends only")
        snapshot(app, "settings-choice-menu")
        privateChoice.tap()
        XCTAssertTrue(Flow.until { (row.value as? String) == "Private" }, "The row still shows \(String(describing: row.value)) after picking Private")
        XCTAssertTrue(row.staticTexts["Private"].exists || app.staticTexts["Private"].exists, "The new value isn't drawn on the row")
        snapshot(app, "settings-choice-picked")
    }

    @MainActor
    func testSwitchRowToggles() {
        let app = launch(route: "settings.privacy")
        let gifts = Flow.labelled(app.switches, beginsWith: "Accept Hydra Cloud gifts")
        gifts.waitOrFail(timeout, "No Accept Hydra Cloud gifts switch")
        XCTAssertEqual(gifts.value as? String, "1")
        gifts.switches.firstMatch.tap()
        XCTAssertTrue(Flow.until { (gifts.value as? String) == "0" }, "Tapping the switch didn't turn it off")
        snapshot(app, "settings-switch-off")

        // Android's `SettingsSwitchRow` is `toggleable` across the whole row: a tap on the title
        // flips it too. Here only the switch itself does, as in iOS Settings.
        XCTExpectFailure("Accepted iOS deviation: SettingsSwitchRow toggles only from its switch, as in iOS Settings (Android's whole row toggles)")
        gifts.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        XCTAssertTrue(Flow.until(4) { (gifts.value as? String) == "1" }, "Tapping the row's title didn't toggle the switch")
    }

    @MainActor
    func testUnblockRemovesTheUser() {
        let app = launch(route: "blockedUsers")
        let vera = Flow.labelled(app.buttons, beginsWith: "Vera, Blocked on")
        vera.waitOrFail(timeout, "Vera isn't on the blocked list")
        app.buttons["Unblock"].tap()
        XCTAssertTrue(app.staticTexts["Vera is unblocked"].waitForExistence(timeout: timeout), "No toast after unblocking")
        XCTAssertTrue(Flow.until { !vera.exists }, "Vera stayed on the blocked list")
        XCTAssertTrue(app.staticTexts["No blocked users"].waitForExistence(timeout: timeout), "The empty list doesn't say so")
        snapshot(app, "settings-unblocked")
    }

    @MainActor
    func testReselectingTheTabScrollsToTop() {
        // At the largest accessibility text size the list is taller than the screen.
        let app = launch(route: "tab.settings", extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        let account = Flow.labelled(app.buttons, beginsWith: "Player One")
        account.waitOrFail(timeout, "No account row")
        Flow.pause(1)
        app.collectionViews.firstMatch.swipeUp()
        Flow.pause(2)
        let signOut = app.buttons["Sign out"]
        XCTAssertTrue(signOut.exists && signOut.isHittable && !(account.exists && account.isHittable), "The settings list didn't scroll down to Sign out")
        snapshot(app, "settings-scrolled")

        // Scrolling down minimized the tab bar, and iOS spends this tap on growing it back without
        // reporting a selection; it still counts as a re-tap (Android's `LocalTabReselects`).
        let atTop = { account.exists && account.isHittable && account.frame.minY < 200 }
        app.tab("Settings").tap()
        XCTAssertTrue(Flow.until(3) { atTop() }, "The first re-tap of Settings didn't scroll back to the top")
        snapshot(app, "settings-reselected-once")
    }
}
