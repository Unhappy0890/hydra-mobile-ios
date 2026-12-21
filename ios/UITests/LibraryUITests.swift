import XCTest

/// The Library tab: a card's long-press actions, removing a game and taking it back with the
/// toast's Undo, and the Sort & filter sheet.
final class LibraryUITests: HydraUITestCase {
    /// A long press on a card opens its actions (Android's `GameActionsSheet`); Remove from library
    /// asks first, hides the card, and Undo on the toast brings it back for good.
    @MainActor
    func testLongPressActionsRemoveThenUndo() {
        let app = launch(route: "tab.library")
        let card = app.libraryCard("Hades").waitOrFail(timeout)
        XCTAssertTrue(app.staticTexts["4 games · Title (A-Z)"].exists)
        card.press(forDuration: 1.0)
        let remove = app.buttons["Remove from library"]
        XCTAssertTrue(remove.waitForExistence(timeout: timeout), "A long press on Hades didn't open its actions")
        for action in ["Open game page for Hades", "Collection", "Pin game", "Hide from others", "Move to Hidden games", "Customize", "Properties"] {
            XCTAssertTrue(app.buttons[action].exists, "No \(action) in the game's actions")
        }
        snapshot(app, "library-actions")

        remove.tap()
        let alert = app.alerts.firstMatch
        alert.waitOrFail(timeout, "Remove from library didn't ask to confirm")
        snapshot(app, "library-remove-confirm")
        alert.buttons["Remove"].tap()

        // The toast holds 4 s: check quickly, then Undo.
        let undo = app.buttons["Undo"]
        XCTAssertTrue(app.staticTexts["Game removed from library"].waitForExistence(timeout: timeout), "No toast after removing")
        XCTAssertTrue(undo.exists, "The toast has no Undo")
        XCTAssertTrue(card.waitUntilGone(2), "Hades still shows after removing it")
        XCTAssertTrue(app.staticTexts["3 games · Title (A-Z)"].exists, "The subtitle didn't count the removal")
        snapshot(app, "library-removed-toast")
        undo.tap()

        XCTAssertTrue(app.libraryCard("Hades").waitForExistence(timeout: timeout), "Undo didn't bring Hades back")
        XCTAssertTrue(app.staticTexts["4 games · Title (A-Z)"].waitForExistence(timeout: timeout))
        // Undo means it stays: still there once the toast would have removed it for real.
        sleep(5)
        XCTAssertTrue(app.libraryCard("Hades").exists, "Hades went away after Undo")
        snapshot(app, "library-undone")

        // The sheet's header opens the game page.
        app.libraryCard("Hades").press(forDuration: 1.0)
        app.buttons["Open game page for Hades"].waitOrFail(timeout).tap()
        XCTAssertTrue(app.navigationBars["Hades"].waitForExistence(timeout: timeout), "The sheet's header didn't open the game page")
    }

    @MainActor
    func testPropertiesShowArtworkAndPlaytimeEditsAtOnce() {
        let app = launch(route: "tab.library")
        app.libraryCard("Hades").waitOrFail(timeout).press(forDuration: 1.0)
        app.buttons["Properties"].waitOrFail(timeout).tap()

        app.buttons["Artwork option 1"].waitOrFail(timeout).tap()
        XCTAssertTrue(app.staticTexts["Artwork updated"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.staticTexts["Custom"].waitForExistence(timeout: timeout), "The cover still shows Default after picking one")
        snapshot(app, "properties-artwork-picked")

        app.buttons["Use default"].tap()
        XCTAssertTrue(app.staticTexts["Artwork reset to default"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.staticTexts["Default"].waitForExistence(timeout: timeout), "The cover still shows Custom after Use default")

        app.buttons["Change"].tap()
        let hours = app.textFields["hours"].waitOrFail(timeout)
        hours.tap()
        hours.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "300")
        app.buttons.matching(identifier: "Update playtime").firstMatch.tap()
        let played = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "You played for 3")).firstMatch
        XCTAssertTrue(played.waitForExistence(timeout: timeout), "The Playtime row kept the old value")
        snapshot(app, "properties-playtime-updated")

        app.buttons["Change"].tap()
        XCTAssertEqual(app.textFields["hours"].waitOrFail(timeout).value as? String, "300", "Change opened with the old playtime")
    }

    /// The toolbar's Sort & filter opens the sheet; a sort picked there applies to the grid.
    @MainActor
    func testSortAndFilterSheetSortsTheGrid() {
        let app = launch(route: "tab.library")
        app.libraryCard("Hades").waitOrFail(timeout)
        app.buttons["Sort & filter"].tap()
        let show = app.buttons["Show 4 games"]
        XCTAssertTrue(show.waitForExistence(timeout: timeout), "Sort & filter didn't open its sheet")
        for section in ["Sort by", "View mode", "Collections"] {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", section)).firstMatch.exists, "No \(section) section")
        }
        snapshot(app, "library-sort-filter")

        app.buttons["Title (Z-A)"].tap()
        XCTAssertTrue(app.buttons["Reset"].waitForExistence(timeout: timeout), "Picking a sort didn't offer Reset")
        show.tap()
        XCTAssertTrue(show.waitUntilGone(timeout), "Show 4 games didn't close the sheet")
        XCTAssertTrue(app.staticTexts["4 games · Title (Z-A)"].waitForExistence(timeout: timeout), "The grid isn't sorted Z-A")
        snapshot(app, "library-sorted")
    }
}
