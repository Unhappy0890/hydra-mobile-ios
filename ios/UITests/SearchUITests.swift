import XCTest

/// Search (`-HydraRoute search`) on the fake catalogue. The field takes focus on open.
final class SearchUITests: HydraUITestCase {
    @MainActor
    private func field(_ app: XCUIApplication) -> XCUIElement {
        app.searchFields["Search the catalogue"]
    }

    /// The submitted list's header ("3 results in the catalogue"): only results show it, never suggestions.
    @MainActor
    private func resultsHeader(_ app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(Flow.predicate("label ENDSWITH %@ OR label ENDSWITH %@", "results in the catalogue", "result in the catalogue")).firstMatch
    }

    @MainActor
    private func suggestionsShown(_ app: XCUIApplication) -> Bool {
        Flow.labelled(app.buttons, beginsWith: "See all").exists || Flow.labelled(app.buttons, beginsWith: "See 1 result").exists
    }

    @MainActor
    func testTypeAQueryAndSeeResults() {
        let app = launch(route: "search")
        field(app).waitOrFail(timeout, "No search field")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "The field didn't take focus on open")
        field(app).typeText("witcher")
        XCTAssertTrue(Flow.labelled(app.buttons, contains: "The Witcher 3").waitForExistence(timeout: timeout), "Typing showed no matches")
        snapshot(app, "search-typing")
        field(app).typeText("\n")
        XCTAssertTrue(resultsHeader(app).waitForExistence(timeout: timeout), "Submitting didn't show the results list")
        XCTAssertFalse(suggestionsShown(app), "Suggestions stayed after submitting")
        XCTAssertTrue(Flow.labelled(app.buttons, contains: "The Witcher 3").exists, "The results don't hold the match")
        snapshot(app, "search-results")
    }

    @MainActor
    func testOpeningAFilterSheetDropsTheKeyboard() {
        let app = launch(route: "search")
        field(app).waitOrFail(timeout, "No search field")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "The field didn't take focus on open")
        app.buttons["Genres"].tap()
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "The keyboard stayed up over the Genres sheet")
        XCTAssertTrue(app.staticTexts["Genres"].waitForExistence(timeout: timeout) || app.navigationBars["Genres"].exists, "The Genres sheet didn't open")
        snapshot(app, "search-filter-sheet")
    }

    @MainActor
    func testPickingARecentSearchShowsItsResults() {
        // `search.recents` seeds the history (celeste, hades, elden ring, the witcher 3).
        let app = launch(route: "search", open: "search.recents")
        let recent = app.buttons["hades"]
        recent.waitOrFail(timeout, "The recent searches never showed")
        snapshot(app, "search-recents")
        recent.tap()
        XCTAssertTrue(resultsHeader(app).waitForExistence(timeout: timeout), "Picking a recent search didn't show results")
        XCTAssertFalse(suggestionsShown(app), "Picking a recent search showed suggestions, not results")
        XCTAssertFalse(app.staticTexts["Games"].exists, "The suggestions' Games heading shows")
        XCTAssertEqual(field(app).value as? String, "hades", "The field doesn't hold the picked search")
        XCTAssertTrue(Flow.labelled(app.buttons, contains: "Hades").exists, "The results don't hold Hades")
        snapshot(app, "search-recent-results")
    }
}
