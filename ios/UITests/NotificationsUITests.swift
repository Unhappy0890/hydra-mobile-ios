import XCTest

/// The inbox (`-HydraRoute notifications`) on the fakes: Dan's friend request (unread, with Accept
/// and Refuse), a review upvote (unread) and a badge (read).
final class NotificationsUITests: HydraUITestCase {
    private let request = "Dan sent you a friend request"
    private let upvote = "Your review of The Witcher 3: Wild Hunt got 3 upvotes"
    private let badge = "You earned a new badge: Early Adopter"

    @MainActor
    private func row(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        Flow.labelled(app.buttons, beginsWith: text)
    }

    @MainActor
    private func openInbox() -> XCUIApplication {
        let app = launch(route: "notifications")
        XCTAssertTrue(row(app, badge).waitForExistence(timeout: timeout), "The inbox never loaded")
        return app
    }

    @MainActor
    func testSwipeToDismiss() {
        let app = openInbox()
        let cell = app.cells.containing(Flow.predicate("label BEGINSWITH %@", badge)).firstMatch
        let target = cell.exists ? cell : row(app, badge)
        target.swipeLeft()
        snapshot(app, "notifications-swiped")
        // A short swipe shows Dismiss; a full one may already have removed the row.
        if row(app, badge).exists, let dismiss = Flow.hittable(app.buttons.matching(Flow.predicate("label == %@", "Dismiss")), timeout: 3) {
            dismiss.tap()
        }
        XCTAssertTrue(Flow.until { !row(app, badge).exists }, "Swiping the badge row away didn't dismiss it")
        XCTAssertTrue(row(app, upvote).exists, "Dismissing one notification took another with it")
    }

    @MainActor
    func testContextMenuDismisses() {
        let app = openInbox()
        row(app, upvote).press(forDuration: 1.2)
        guard let dismiss = Flow.hittable(app.buttons.matching(Flow.predicate("label == %@", "Dismiss")), timeout: 5) else {
            snapshot(app, "notifications-context-menu-missing")
            return XCTFail("Long-pressing a notification showed no Dismiss menu")
        }
        snapshot(app, "notifications-context-menu")
        dismiss.tap()
        XCTAssertTrue(Flow.until { !row(app, upvote).exists }, "Dismiss from the context menu didn't remove the row")
        XCTAssertTrue(row(app, badge).exists, "Dismissing one notification took another with it")
    }

    @MainActor
    func testAcceptFriendRequest() {
        let app = openInbox()
        app.buttons["Accept"].waitOrFail(timeout, "The friend request has no Accept").tap()
        XCTAssertTrue(Flow.labelled(app.staticTexts, contains: "Friend request accepted").waitForExistence(timeout: timeout), "Accepting showed nothing")
        XCTAssertTrue(Flow.until { !app.buttons["Accept"].exists && !app.buttons["Refuse"].exists }, "Accept and Refuse stayed after answering")
        XCTAssertTrue(Flow.labelled(app.buttons, contains: "Friend request accepted").exists, "The row doesn't say the request was accepted")
        snapshot(app, "notifications-accepted")
    }

    @MainActor
    func testRefuseFriendRequest() {
        let app = openInbox()
        app.buttons["Refuse"].waitOrFail(timeout, "The friend request has no Refuse").tap()
        XCTAssertTrue(Flow.labelled(app.staticTexts, contains: "Friend request refused").waitForExistence(timeout: timeout), "Refusing showed nothing")
        XCTAssertTrue(Flow.until { !app.buttons["Accept"].exists && !app.buttons["Refuse"].exists }, "Accept and Refuse stayed after answering")
        XCTAssertTrue(Flow.labelled(app.buttons, contains: "Friend request refused").exists, "The row doesn't say the request was refused")
        snapshot(app, "notifications-refused")
    }
}
