import XCTest

/// Elements the tabs, Library, game and chat tests share, found by the labels the app already gives
/// them (no identifiers needed so far).
extension XCUIApplication {
    /// A Library card. Cards read as one element: "Hades, 15 hours played, 12 of 49 achievements".
    func libraryCard(_ title: String) -> XCUIElement {
        otherElements.matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), ")).firstMatch
    }

    /// Home's featured game, the first thing on Home: at the top only while Home is.
    var homeHero: XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH 'The Witcher 3: Wild Hunt, Hunt monsters'")).firstMatch
    }

    /// A chat's text field, whose placeholder is "Message <friend>".
    func chatField(_ friend: String) -> XCUIElement {
        textFields.matching(NSPredicate(format: "placeholderValue == %@", "Message \(friend)")).firstMatch
    }

    /// A chat bubble. Bubbles read "Ana: Up for Hades tonight?, 10:30" and "You: …, 10:40".
    func chatMessage(startingWith text: String) -> XCUIElement {
        staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    /// The system photo picker (PHPicker, out of process but in the app's tree): its photo grid.
    var photoPickerGrid: XCUIElement { otherElements["photos_sectioned_layout"].firstMatch }

    /// The photo picker's bottom bar title.
    var photoPickerTitle: XCUIElement { staticTexts["Select Photos"].firstMatch }

    /// A chat bubble, once the chat has finished its first layout (it scrolls to the latest
    /// message and marks it read): a swipe sent before that can land on a moving list.
    func settledChatMessage(_ text: String) -> XCUIElement {
        let message = chatMessage(startingWith: text).waitOrFail(10, "No message starting \"\(text)\"")
        _ = buttons["Add images"].waitUntilHittable(5)
        Thread.sleep(forTimeInterval: 1)
        return message
    }

    /// A drag to the right from a point on screen, as a thumb does for back or reply. A synthesized
    /// drag that starts 2 pt from the edge misses the system's edge pan now and then when quick
    /// (about two times in three at `.fast`, once in a while at 1000 pt/s, on any row and on empty
    /// space alike, with no reply either); at `.slow` it hasn't missed. So edge swipes pass `.slow`.
    func dragRight(fromX x: CGFloat, y: CGFloat, by distance: CGFloat = 260, velocity: XCUIGestureVelocity = XCUIGestureVelocity(1000)) {
        let start = coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: distance, dy: 0)), withVelocity: velocity, thenHoldForDuration: 0)
    }
}

// MARK: - Gestures, waits and tabs these suites share (kept out of `HydraUITestCase.swift`)

extension HydraUITestCase {
    /// Runs `checks` as expected failures for a known app bug, `reason`, and carries on with the
    /// test either way. Strict: once the bug is fixed the checks pass, and the test fails to say so.
    @MainActor
    func expectFailure(_ reason: String, _ checks: () -> Void) {
        let carryOn = continueAfterFailure
        continueAfterFailure = true
        XCTExpectFailure(reason, strict: true, failingBlock: checks)
        continueAfterFailure = carryOn
    }
}

extension XCUIApplication {
    /// Taps a tab. Scrolling down minimizes the iOS 26 bar (`.tabBarMinimizeBehavior(.onScrollDown)`)
    /// to the selected tab alone, valued "Collapsed", and a tap on it only expands the bar; so a
    /// collapsed bar is expanded first.
    func tapTab(_ title: String) {
        let collapsed = tabBars.buttons.matching(NSPredicate(format: "value == 'Collapsed'")).firstMatch
        if collapsed.exists {
            collapsed.tap()
            _ = tab(title).waitUntilHittable(3)
        }
        tab(title).tap()
    }

    /// The back button of the screen on top.
    var backButton: XCUIElement { navigationBars.buttons.matching(identifier: "BackButton").firstMatch }

    /// The system's interactive pop: a slow drag from the screen's left edge across most of it
    /// (quick synthesized drags from the edge miss the edge pan now and then: see `dragRight`).
    func swipeBackFromEdge() {
        let start = coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 2, dy: 0))
        start.press(forDuration: 0.05, thenDragTo: coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0)
    }

    func cancelledSwipeBackFromEdge() {
        let pressBeforeDrag: TimeInterval = 0.1
        let holdSoTheReleaseHasNoSpeed: TimeInterval = 0.5
        let edge = coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 2, dy: 0))
        let shortOfHalfway = coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
        edge.press(forDuration: pressBeforeDrag, thenDragTo: shortOfHalfway, withVelocity: .slow, thenHoldForDuration: holdSoTheReleaseHasNoSpeed)
    }

    /// Swipes the screen's main scroll view up until `element` can be tapped, at most `swipes` times.
    func scrollToElement(_ element: XCUIElement, swipes: Int = 12) {
        let scroll = scrollViews.firstMatch
        var left = swipes
        while left > 0, !(element.exists && element.isHittable) {
            scroll.swipeUp(velocity: .slow)
            left -= 1
        }
    }
}

extension XCUIElement {
    /// Waits until the element is gone (or no longer on screen); false if it's still there.
    func waitUntilGone(_ timeout: TimeInterval = 10) -> Bool {
        let gone = NSPredicate(format: "exists == false OR hittable == false")
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: gone, object: self)], timeout: timeout) == .completed
    }

    /// Waits until the element can be tapped; false if it can't by then.
    func waitUntilHittable(_ timeout: TimeInterval = 10) -> Bool {
        let hittable = NSPredicate(format: "exists == true AND hittable == true")
        return XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: hittable, object: self)], timeout: timeout) == .completed
    }
}
