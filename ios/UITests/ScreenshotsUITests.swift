import XCTest

/// A game's screenshots (`-HydraRoute gameScreenshots`) on the seeded fakes (`screenshots.mine`):
/// My Screenshots holds your s-1 (4 likes, 4 comments), s-4 (1 like), s-5 (12), s-6 (0), in that
/// order, so the like count says which one the page shows.
final class ScreenshotsUITests: HydraUITestCase {
    /// The page's like button ("Like" or "Unlike", the count as its value).
    @MainActor
    private func likeButton(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(Flow.predicate("label IN %@", ["Like", "Unlike"])).firstMatch
    }

    @MainActor
    private func showsLikes(_ app: XCUIApplication, _ likes: String, timeout: TimeInterval = 10) -> Bool {
        Flow.until(timeout) { (likeButton(app).value as? String) == likes }
    }

    /// Launches on the grid, then opens its first card (s-1).
    @MainActor
    private func openFirstScreenshot() -> XCUIApplication {
        let app = launch(route: "gameScreenshots", open: "screenshots.mine")
        let card = app.buttons["Sunset over Velen"].firstMatch
        card.waitOrFail(timeout, "The grid's first card never showed")
        snapshot(app, "screenshots-grid")
        card.tap()
        XCTAssertTrue(app.navigationBars["The Witcher 3: Wild Hunt"].waitForExistence(timeout: timeout), "The screenshot page didn't open")
        XCTAssertTrue(showsLikes(app, "4"), "The page isn't showing s-1 (4 likes): \(String(describing: likeButton(app).value))")
        return app
    }

    @MainActor
    func testOpenFromGridSwipeToNextAndBack() {
        let app = openFirstScreenshot()
        XCTAssertFalse(app.buttons["Previous"].exists, "The first screenshot offers a previous one")
        XCTAssertTrue(app.buttons["Next"].exists, "No Next arrow on the first of four")

        app.scrollViews.firstMatch.buttons["Sunset over Velen"].firstMatch.swipeLeft()
        XCTAssertTrue(showsLikes(app, "1"), "Swiping left didn't move to s-4 (1 like)")
        XCTAssertTrue(app.buttons["Previous"].waitForExistence(timeout: timeout), "No Previous arrow on the second screenshot")
        snapshot(app, "screenshots-swiped-next")

        app.scrollViews.firstMatch.buttons["Sunset over Velen"].firstMatch.swipeRight()
        XCTAssertTrue(
            app.navigationBars["The Witcher 3: Wild Hunt"].waitForExistence(timeout: 2) && !app.navigationBars["Screenshots"].exists,
            "Swiping right over the screenshot left the page instead of going back to s-1"
        )
        XCTAssertTrue(showsLikes(app, "4"), "Swiping right didn't go back to s-1 (4 likes)")
        snapshot(app, "screenshots-swiped-back")

        // The arrows do the same.
        app.buttons["Next"].tap()
        XCTAssertTrue(showsLikes(app, "1"), "The Next arrow didn't move to s-4")
        app.buttons["Previous"].tap()
        XCTAssertTrue(showsLikes(app, "4"), "The Previous arrow didn't go back to s-1")
    }

    @MainActor
    func testLikeTogglesAndCounts() {
        let app = openFirstScreenshot()
        likeButton(app).tap()
        XCTAssertTrue(Flow.until { likeButton(app).label == "Unlike" && (likeButton(app).value as? String) == "5" }, "Liking didn't show Unlike, 5")
        snapshot(app, "screenshots-liked")
        likeButton(app).tap()
        XCTAssertTrue(Flow.until { likeButton(app).label == "Like" && (likeButton(app).value as? String) == "4" }, "Unliking didn't go back to Like, 4")
    }

    @MainActor
    func testCommentBarTypesAndPosts() {
        let app = openFirstScreenshot()
        // By identifier: its placeholder goes once there's a draft.
        let field = app.textFields["screenshot.commentField"]
        field.waitOrFail(timeout, "No comment field")
        XCTAssertEqual(field.placeholderValue, "Write a comment")
        let send = app.buttons["Comment"]
        XCTAssertFalse(send.isEnabled, "Comment is enabled with an empty draft")

        XCTAssertTrue(field.isHittable, "The comment field isn't hittable: something is drawn over it")
        field.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: timeout), "Tapping the comment field didn't raise the keyboard")
        field.typeText("Great light")
        XCTAssertTrue(Flow.until { send.isEnabled }, "Comment stayed disabled with a draft")
        XCTAssertTrue(Flow.labelled(app.staticTexts, beginsWith: "11/").waitForExistence(timeout: timeout), "No character counter for the draft")
        snapshot(app, "screenshots-comment-typing")
        // The bar rides above the keyboard.
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(field.isHittable, "The comment field isn't hittable over the keyboard")
        XCTAssertLessThanOrEqual(field.frame.maxY, keyboard.frame.minY, "The keyboard covers the comment field (field \(field.frame), keyboard \(keyboard.frame))")
        XCTAssertLessThanOrEqual(send.frame.maxY, keyboard.frame.minY, "The keyboard covers the Comment button")

        send.tap()
        XCTAssertTrue(app.staticTexts["Comment posted"].waitForExistence(timeout: timeout), "No \"Comment posted\" toast")
        XCTAssertTrue(app.staticTexts["5 comments"].waitForExistence(timeout: timeout), "The header didn't count the new comment")
        XCTAssertTrue(Flow.until { (field.value as? String ?? "").isEmpty || (field.value as? String) == "Write a comment" }, "The draft wasn't cleared after posting")
        snapshot(app, "screenshots-comment-posted")
    }

    @MainActor
    func testDeleteOwnConfirmsThenPopsToGridWithToast() {
        let app = openFirstScreenshot()
        app.navigationBars.buttons["More options"].tap()
        Flow.tapButton(app, "Delete screenshot")
        XCTAssertTrue(app.staticTexts["Delete screenshot?"].waitForExistence(timeout: timeout), "No delete confirmation")
        XCTAssertTrue(app.staticTexts["This screenshot, its likes and its comments will be removed. This can't be undone."].exists, "The confirmation lost its message")
        snapshot(app, "screenshots-delete-confirm")
        Flow.tapButton(app, "Delete screenshot")

        XCTAssertTrue(app.navigationBars["Screenshots"].waitForExistence(timeout: timeout), "Deleting didn't pop back to the grid")
        XCTAssertTrue(app.staticTexts["Screenshot deleted"].waitForExistence(timeout: 3), "No \"Screenshot deleted\" toast over the grid")
        snapshot(app, "screenshots-deleted-toast")
        // s-1 is gone: the grid now starts with s-4 (1 like).
        let firstLike = Flow.labelled(app.switches, beginsWith: "Like,")
        XCTAssertTrue(Flow.until { firstLike.label == "Like, 1 like" }, "The deleted screenshot is still first in the grid: \(firstLike.label)")
    }
}
