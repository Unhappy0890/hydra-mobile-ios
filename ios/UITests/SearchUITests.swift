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
    func testBackToHomeTakesTheKeyboardAway() {
        let app = launch()
        app.buttons["Search games"].waitOrFail(timeout).tap()
        field(app).waitOrFail(timeout, "No search field")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "The field didn't take focus on open")
        field(app).typeText("witcher")
        app.backButton.tap()
        app.buttons["Search games"].waitOrFail(timeout, "Back didn't return to Home")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "The keyboard stayed up over Home")
        XCTAssertFalse(field(app).exists, "The search field stayed over Home")
        app.tapTab("Library")
        XCTAssertTrue(app.libraryCard("Hades").waitForExistence(timeout: timeout), "The tab bar didn't take the tap")
    }

    @MainActor
    func testCancelledBackSwipeKeepsTheSearch() {
        let app = launch()
        app.buttons["Search games"].waitOrFail(timeout).tap()
        field(app).waitOrFail(timeout, "No search field")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "The field didn't take focus on open")
        field(app).typeText("witcher")
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.5)
        XCTAssertTrue(field(app).waitForExistence(timeout: timeout), "The back swipe didn't cancel")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "The keyboard didn't come back after a cancelled back swipe")
        XCTAssertEqual(field(app).value as? String, "witcher", "The query didn't come back after a cancelled back swipe")
        field(app).typeText(" wild")
        XCTAssertEqual(field(app).value as? String, "witcher wild", "Typing after a cancelled back swipe was dropped")
        app.backButton.tap()
        app.buttons["Search games"].waitOrFail(timeout, "Back didn't return to Home")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "The keyboard stayed up over Home")
    }

    @MainActor
    func testNextSuggestionOpensAnotherGame() {
        let app = launch(route: "search")
        Flow.labelled(app.buttons, beginsWith: "Surprise me").waitOrFail(timeout, "No Surprise me card").tap()
        let next = app.buttons["Next suggestion"].waitOrFail(timeout, "Surprise me opened no game")
        XCTAssertTrue(Flow.until { !app.navigationBars.firstMatch.identifier.isEmpty }, "The surprise game has no title")
        let first = app.navigationBars.firstMatch.identifier
        next.tap()
        XCTAssertTrue(Flow.until {
            let title = app.navigationBars.firstMatch.identifier
            return !title.isEmpty && title != first
        }, "Next suggestion didn't load another game than \(first)")
        app.backButton.tap()
        XCTAssertTrue(field(app).waitForExistence(timeout: timeout), "Back didn't return to Search in one step")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "Search didn't focus the field again after the game")
        field(app).typeText("witcher")
        XCTAssertTrue(Flow.until { suggestionsShown(app) }, "Typing after the game showed no suggestions")
        XCTAssertEqual(field(app).value as? String, "witcher", "The field dropped what was typed after the game")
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
