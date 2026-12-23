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
    private func clearButton(_ app: XCUIApplication) -> XCUIElement {
        app.navigationBars.buttons["Clear search"]
    }

    @MainActor
    func testBackButtonAndFieldShareARow() {
        let app = launch()
        app.buttons["Search games"].waitOrFail(timeout).tap()
        field(app).waitOrFail(timeout, "No search field")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "The field didn't take focus on open")
        let back = app.backButton.waitOrFail(timeout, "No back button").frame
        let search = field(app).frame
        let rowAlignmentTolerance: CGFloat = 2
        let smallestShareOfTheWidth: CGFloat = 0.6
        XCTAssertEqual(back.midY, search.midY, accuracy: rowAlignmentTolerance, "The back button and the field aren't in one row")
        XCTAssertGreaterThan(search.minX, back.maxX, "The field overlaps the back button")
        XCTAssertGreaterThan(search.width, app.frame.width * smallestShareOfTheWidth, "The field doesn't fill the row")
    }

    @MainActor
    func testClearButtonShowsOnlyWithTextAndKeepsTheKeyboard() {
        let app = launch(route: "search")
        field(app).waitOrFail(timeout, "No search field")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "The field didn't take focus on open")
        XCTAssertFalse(clearButton(app).exists, "An empty field has a clear button")
        field(app).typeText("witcher")
        let clear = clearButton(app).waitOrFail(timeout, "A field with text has no clear button")
        let smallestTarget: CGFloat = 44
        XCTAssertGreaterThanOrEqual(clear.frame.width, smallestTarget, "The clear button is too narrow")
        XCTAssertGreaterThanOrEqual(clear.frame.height, smallestTarget, "The clear button is too short")
        clear.tap()
        XCTAssertTrue(clear.waitForNonExistence(timeout: timeout), "The clear button stayed on an empty field")
        XCTAssertTrue(Flow.keyboardShown(app), "Clearing dropped the keyboard")
        field(app).typeText("hades")
        XCTAssertEqual(field(app).value as? String, "hades", "The field dropped what was typed after clearing")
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
    func testPullingDownKeepsSearchOpen() {
        let app = launch()
        app.buttons["Search games"].waitOrFail(timeout).tap()
        field(app).waitOrFail(timeout, "No search field")
        Flow.pause(1.5)
        Flow.drag(app, from: CGVector(dx: 0.5, dy: 0.2), to: CGVector(dx: 0.5, dy: 0.85))
        Flow.pause(1.5)
        XCTAssertTrue(field(app).exists, "Pulling down closed Search")
        XCTAssertFalse(app.buttons["Your profile"].exists, "Pulling down went back to Home")
        snapshot(app, "search-pulled")
    }

    @MainActor
    func testCancelledBackSwipeKeepsTheSearch() {
        let app = launch()
        app.buttons["Search games"].waitOrFail(timeout).tap()
        field(app).waitOrFail(timeout, "No search field")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "The field didn't take focus on open")
        field(app).typeText("witcher")
        app.cancelledSwipeBackFromEdge()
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
    func testCancelledBackSwipeKeepsASubmittedSearch() {
        let app = launch()
        submitThenCancelABackSwipe(app)
        XCTAssertTrue(Flow.until { field(app).value as? String == "witcher" }, "The query didn't come back after a cancelled back swipe")
        let lateRefocusWindow: TimeInterval = 2
        Flow.pause(lateRefocusWindow)
        snapshot(app, "search-cancelled-swipe-submitted")
        XCTAssertEqual(field(app).value as? String, "witcher", "The query didn't stay after a cancelled back swipe")
        XCTAssertFalse(Flow.keyboardShown(app), "A cancelled back swipe raised the keyboard")
        XCTAssertTrue(resultsHeader(app).exists, "A cancelled back swipe changed the results")
        field(app).tap()
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "Tapping the field didn't raise the keyboard")
        XCTAssertEqual(field(app).value as? String, "witcher", "Tapping the field lost the query")
        app.backButton.tap()
        app.buttons["Search games"].waitOrFail(timeout, "Back didn't return to Home")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "The keyboard stayed up over Home")
        XCTAssertFalse(field(app).exists, "The search field stayed over Home")
    }

    @MainActor
    func testClearingTheFieldAfterACancelledBackSwipe() {
        let app = launch()
        submitThenCancelABackSwipe(app)
        XCTAssertTrue(Flow.until { field(app).value as? String == "witcher" }, "The query didn't come back after a cancelled back swipe")
        clearButton(app).tap()
        XCTAssertTrue(Flow.labelled(app.buttons, beginsWith: "Surprise me").waitForExistence(timeout: timeout), "Clearing the field kept the old results")
        field(app).typeText("hades")
        XCTAssertTrue(Flow.until { suggestionsShown(app) }, "Typing after clearing showed no suggestions")
        XCTAssertEqual(field(app).value as? String, "hades", "The field dropped what was typed after clearing")
    }

    @MainActor
    private func submitThenCancelABackSwipe(_ app: XCUIApplication) {
        app.buttons["Search games"].waitOrFail(timeout).tap()
        field(app).waitOrFail(timeout, "No search field")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "The field didn't take focus on open")
        field(app).typeText("witcher")
        Flow.labelled(app.buttons, beginsWith: "See 1 result").waitOrFail(timeout, "Typing showed no suggestions").tap()
        XCTAssertTrue(resultsHeader(app).waitForExistence(timeout: timeout), "Submitting didn't show the results list")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "Submitting kept the keyboard up")
        app.cancelledSwipeBackFromEdge()
        XCTAssertTrue(field(app).waitForExistence(timeout: timeout), "The back swipe didn't cancel")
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
