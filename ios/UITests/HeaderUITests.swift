import XCTest

final class HeaderUITests: HydraUITestCase {
    @MainActor
    func testAvatarOnEveryTabOpensYourProfile() {
        for tab in ["home", "library", "friends", "ranking"] {
            let app = launch(route: "tab.\(tab)")
            app.buttons["Your profile"].waitOrFail(timeout, "\(tab) has no avatar").tap()
            XCTAssertTrue(app.navigationBars["Player One"].waitForExistence(timeout: timeout), "\(tab)'s avatar didn't open your profile")
        }
    }

    @MainActor
    func testFriendsSearchButtonOpensTheField() {
        let app = launch(route: "tab.friends")
        XCTAssertTrue(app.staticTexts["Marina"].waitForExistence(timeout: timeout), "Friends never loaded")
        XCTAssertFalse(app.searchFields["Search friends"].exists, "Search should start closed")
        app.navigationBars.buttons["Search"].waitOrFail(timeout, "Friends has no search button").tap()
        let field = app.searchFields["Search friends"].waitOrFail(timeout, "Search didn't open")
        field.typeText("Carla")
        XCTAssertTrue(app.staticTexts["Carla"].waitForExistence(timeout: timeout), "The match isn't shown")
        XCTAssertFalse(app.staticTexts["Marina"].exists, "Search didn't filter the list")
        snapshot(app, "friends-search")

        app.buttons.matching(NSPredicate(format: "label ==[c] 'close'")).firstMatch
            .waitOrFail(timeout, "Search has no close button").tap()
        XCTAssertTrue(app.staticTexts["Marina"].waitForExistence(timeout: timeout), "Closing search left the list filtered")
        XCTAssertFalse(app.searchFields["Search friends"].exists, "The field stayed open")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "The keyboard stayed up")

        app.navigationBars.buttons["Search"].waitOrFail(timeout, "The search button didn't come back").tap()
        let reopened = app.searchFields["Search friends"].waitOrFail(timeout, "Search didn't reopen")
        XCTAssertNotEqual(reopened.value as? String, "Carla", "The query survived closing search")
    }
}
