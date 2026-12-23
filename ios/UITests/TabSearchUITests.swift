import XCTest

final class TabSearchUITests: HydraUITestCase {
    private struct TabSearch {
        let route: String
        let prompt: String
        let query: String
        let action: String
    }

    private static let friends = TabSearch(route: "tab.friends", prompt: "Search friends", query: "Carla", action: "New conversation")
    private static let library = TabSearch(route: "tab.library", prompt: "Search library", query: "hades", action: "Sort & filter")
    private static let reopenWindow: TimeInterval = 3
    private static let smallestTarget: CGFloat = 44

    @MainActor
    private func openButton(_ app: XCUIApplication, _ search: TabSearch) -> XCUIElement {
        app.navigationBars.buttons[search.prompt]
    }

    @MainActor
    private func closeButton(_ app: XCUIApplication) -> XCUIElement {
        app.navigationBars.buttons["Close search"]
    }

    @MainActor
    private func openSearch(_ app: XCUIApplication, _ search: TabSearch) -> XCUIElement {
        openButton(app, search).waitOrFail(timeout, "No search button").tap()
        let field = app.searchFields[search.prompt].waitOrFail(timeout, "Search didn't open")
        XCTAssertTrue(Flow.until { Flow.keyboardShown(app) }, "Opening search didn't raise the keyboard")
        return field
    }

    @MainActor
    private func assertClosesWithOneTap(_ search: TabSearch) {
        let app = launch(route: search.route)
        openSearch(app, search).typeText(search.query)
        closeButton(app).waitOrFail(timeout, "Search has no close button").tap()
        XCTAssertTrue(app.searchFields[search.prompt].waitForNonExistence(timeout: timeout), "The field stayed open")
        Flow.pause(Self.reopenWindow)
        snapshot(app, "\(search.route)-search-closed")
        XCTAssertFalse(app.searchFields[search.prompt].exists, "Search opened again by itself")
        XCTAssertFalse(Flow.keyboardShown(app), "The keyboard stayed up")
        let reopened = openSearch(app, search)
        XCTAssertNotEqual(reopened.value as? String, search.query, "The query survived closing search")
    }

    @MainActor
    func testFriendsSearchStaysClosed() {
        assertClosesWithOneTap(Self.friends)
    }

    @MainActor
    func testLibrarySearchStaysClosed() {
        assertClosesWithOneTap(Self.library)
    }

    @MainActor
    func testFieldSharesTheTopRowWithTheOtherButtons() {
        for search in [Self.friends, Self.library] {
            let app = launch(route: search.route)
            let button = openButton(app, search).waitOrFail(timeout, "\(search.route) has no search button").frame
            XCTAssertGreaterThanOrEqual(button.width.rounded(), Self.smallestTarget, "\(search.route)'s search button is too narrow")
            XCTAssertGreaterThanOrEqual(button.height.rounded(), Self.smallestTarget, "\(search.route)'s search button is too short")
            let field = openSearch(app, search)
            field.typeText(search.query)
            let close = closeButton(app).waitOrFail(timeout, "\(search.route)'s search has no close button")
            let rowAlignmentTolerance: CGFloat = 2
            XCTAssertEqual(close.frame.midY, field.frame.midY, accuracy: rowAlignmentTolerance, "\(search.route)'s field and close button aren't in one row")
            XCTAssertEqual(close.frame.midY, button.midY, accuracy: rowAlignmentTolerance, "\(search.route)'s field left the top row")
            XCTAssertGreaterThanOrEqual(close.frame.minX, field.frame.maxX, "\(search.route)'s field runs under the close button")
            XCTAssertGreaterThanOrEqual(close.frame.width.rounded(), Self.smallestTarget, "\(search.route)'s close button is too narrow")
            XCTAssertGreaterThanOrEqual(close.frame.height.rounded(), Self.smallestTarget, "\(search.route)'s close button is too short")
            XCTAssertFalse(app.buttons["Clear search"].exists, "\(search.route)'s search has two X buttons")
            for label in [search.action, "Your profile"] {
                let other = app.navigationBars.buttons[label]
                XCTAssertTrue(other.isHittable, "\(label) went away while searching")
                XCTAssertGreaterThanOrEqual(other.frame.minX, close.frame.maxX, "The field runs under \(label)")
            }
        }
    }

    @MainActor
    func testSortingALibrarySearchKeepsTheQuery() {
        let app = launch(route: Self.library.route)
        openSearch(app, Self.library).typeText(Self.library.query)
        app.staticTexts["1 game · Title (A-Z)"].waitOrFail(timeout, "The search doesn't show its count and sort")
        app.navigationBars.buttons[Self.library.action].tap()
        app.buttons["Title (Z-A)"].waitOrFail(timeout, "Sort & filter didn't open over the search")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "The keyboard stayed up over Sort & filter")
        app.buttons["Title (Z-A)"].tap()
        app.buttons["Show 1 game"].tap()
        app.staticTexts["1 game · Title (Z-A)"].waitOrFail(timeout, "The new sort isn't shown during the search")
        assertStillSearching(app, Self.library)
    }

    @MainActor
    func testNewConversationFollowsTheFriendsSearch() {
        let app = launch(route: Self.friends.route)
        let field = openSearch(app, Self.friends)
        let pencil = app.navigationBars.buttons[Self.friends.action]
        XCTAssertTrue(pencil.isEnabled, "New conversation is off with friends listed")
        field.typeText("zzz")
        XCTAssertTrue(Flow.until { !pencil.isEnabled }, "New conversation stayed on with no match")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + Self.friends.query)
        XCTAssertTrue(Flow.until { pencil.isEnabled }, "New conversation stayed off with a match")
        pencil.tap()
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "The keyboard stayed up over the friend picker")
        let title = app.staticTexts[Self.friends.action].firstMatch.waitOrFail(timeout, "The friend picker has no title")
        let grab = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let pressBeforeDrag: TimeInterval = 0.1
        let nearScreenBottom = CGVector(dx: 0.5, dy: 0.98)
        grab.press(forDuration: pressBeforeDrag, thenDragTo: app.coordinate(withNormalizedOffset: nearScreenBottom))
        XCTAssertTrue(pencil.waitUntilHittable(timeout), "The friend picker didn't close")
        assertStillSearching(app, Self.friends)
    }

    @MainActor
    func testFriendsSearchStaysOpenWithoutTheKeyboardAfterAProfile() {
        let app = launch(route: Self.friends.route)
        openSearch(app, Self.friends).typeText(Self.friends.query)
        app.staticTexts["Carla"].waitOrFail(timeout, "The match isn't shown").tap()
        app.backButton.waitOrFail(timeout, "Carla's profile didn't open")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "The keyboard stayed up over the profile")
        app.swipeBackFromEdge()
        assertStillSearching(app, Self.friends)
    }

    @MainActor
    func testLibrarySearchStaysOpenAcrossTabs() {
        let app = launch(route: Self.library.route)
        openSearch(app, Self.library).typeText("\(Self.library.query)\n")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "Submitting kept the keyboard up")
        app.tapTab("Friends")
        app.staticTexts["Marina"].waitOrFail(timeout, "Friends never loaded")
        XCTAssertFalse(app.searchFields.firstMatch.exists, "The Library search followed to Friends")
        app.tapTab("Library")
        assertStillSearching(app, Self.library)
        app.tapTab("Library")
        assertStillSearching(app, Self.library)
    }

    @MainActor
    func testFriendsSearchStaysOpenAcrossTheBackground() {
        let app = launch(route: Self.friends.route)
        openSearch(app, Self.friends).typeText("\(Self.friends.query)\n")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "Submitting kept the keyboard up")
        XCUIDevice.shared.press(.home)
        app.activate()
        assertStillSearching(app, Self.friends)
    }

    @MainActor
    private func assertStillSearching(_ app: XCUIApplication, _ search: TabSearch) {
        let field = app.searchFields[search.prompt].waitOrFail(timeout, "Search closed by itself")
        Flow.pause(Self.reopenWindow)
        XCTAssertEqual(field.value as? String, search.query, "The query was lost")
        XCTAssertFalse(Flow.keyboardShown(app), "The keyboard came up by itself")
    }

    @MainActor
    func testLibraryRecentSearchesAndSubmit() {
        let app = launch(route: Self.library.route, open: "library.search")
        let field = app.searchFields[Self.library.prompt].waitOrFail(timeout, "Search didn't open")
        let recents = app.staticTexts["Recent searches"]
        recents.waitOrFail(timeout, "The recent searches never showed")
        app.buttons["elden"].waitOrFail(timeout, "The history doesn't hold elden").tap()
        XCTAssertTrue(recents.waitForNonExistence(timeout: timeout), "The suggestions stayed over the results")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "Picking a recent search kept the keyboard up")
        XCTAssertEqual(field.value as? String, "elden", "The field doesn't hold the picked search")
        XCTAssertTrue(app.libraryCard("ELDEN RING").exists, "The results don't hold the match")
        XCTAssertFalse(app.libraryCard("Hades").exists, "The results aren't filtered")

        field.tap()
        recents.waitOrFail(timeout, "Focusing the field didn't bring the suggestions back")
        field.typeText("\n")
        XCTAssertTrue(recents.waitForNonExistence(timeout: timeout), "Search on the keyboard left the suggestions up")
        XCTAssertTrue(app.libraryCard("ELDEN RING").exists, "Search on the keyboard didn't show the results")

        closeButton(app).tap()
        _ = openSearch(app, Self.library)
        recents.waitOrFail(timeout, "Search reopened without its history")
        app.buttons["Remove from history"].firstMatch.tap()
        XCTAssertTrue(app.buttons["elden"].waitForNonExistence(timeout: timeout), "Remove from history kept the search")
        app.buttons["Clear"].tap()
        XCTAssertTrue(recents.waitForNonExistence(timeout: timeout), "Clear kept the history")
        XCTAssertTrue(Flow.keyboardShown(app), "Clearing the history dropped the keyboard")
    }

    @MainActor
    func testLibrarySuggestionOpensItsGameAndComesBackToTheSearch() {
        let app = launch(route: Self.library.route)
        openSearch(app, Self.library).typeText(Self.library.query)
        app.staticTexts["Suggestions"].waitOrFail(timeout, "Typing suggested no games")
        app.buttons["Hades"].tap()
        XCTAssertTrue(app.navigationBars["Hades"].waitForExistence(timeout: timeout), "The suggestion didn't open its game")
        XCTAssertTrue(Flow.until { !Flow.keyboardShown(app) }, "The keyboard stayed up over the game")
        app.backButton.tap()
        assertStillSearching(app, Self.library)
        XCTAssertFalse(app.staticTexts["Suggestions"].exists, "The suggestions came back without the keyboard")
    }

    @MainActor
    func testRestoredLibrarySearchShowsItsQueryWithoutTheKeyboard() {
        let app = launch(route: Self.library.route, open: "library.restored")
        let field = app.searchFields[Self.library.prompt].waitOrFail(timeout, "The restored search isn't open")
        Flow.pause(Self.reopenWindow)
        XCTAssertEqual(field.value as? String, "ha", "The field doesn't hold the restored query")
        XCTAssertFalse(Flow.keyboardShown(app), "A restored search raised the keyboard")
        XCTAssertFalse(app.libraryCard("ELDEN RING").exists, "The restored query doesn't filter")
        closeButton(app).tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: timeout), "The restored search didn't close")
        XCTAssertTrue(app.libraryCard("ELDEN RING").waitForExistence(timeout: timeout), "Closing left the grid filtered")
    }
}
