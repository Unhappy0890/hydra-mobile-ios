import XCTest

/// The tab shell (`App/TabShell.swift`, HydraUI's `TabNavigation`): one stack per tab, the selected
/// tab tapped again pops to its root and then scrolls it to the top, and the bar shows on pushed
/// screens but not in a chat. These follow iOS conventions over Android's, as `TabShell` documents.
final class TabsUITests: HydraUITestCase {
    /// Each tab keeps the screens it was left on while another tab is used, and tapping it again
    /// pops its whole stack.
    @MainActor
    func testEachTabKeepsItsStackAndReselectPopsIt() {
        let app = launch(route: "tab.library")
        app.libraryCard("Hades").waitOrFail(timeout).tap()
        app.navigationBars["Hades"].waitOrFail(timeout, "Tapping the Hades card didn't open its game page")
        // A second screen on Library's stack: the game's reviews.
        let seeAll = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'See all' AND label ENDSWITH 'reviews'")).firstMatch
        app.scrollToElement(seeAll)
        seeAll.tap()
        let reviews = app.navigationBars["Reviews"]
        reviews.waitOrFail(timeout, "See all reviews didn't open Reviews")

        app.tapTab("Friends")
        app.navigationBars["Friends"].waitOrFail(timeout)
        // Carla's row (not her Message button) opens her profile.
        app.buttons["Carla"].firstMatch.waitOrFail(timeout).tap()
        XCTAssertTrue(app.backButton.waitForExistence(timeout: timeout), "Tapping Carla didn't push her profile")
        snapshot(app, "tabs-friends-pushed")

        app.tapTab("Library")
        XCTAssertTrue(reviews.waitForExistence(timeout: timeout), "Library lost its pushed screens after a tab switch")
        snapshot(app, "tabs-library-kept")

        app.tapTab("Friends")
        XCTAssertTrue(app.backButton.waitForExistence(timeout: timeout), "Friends lost its pushed profile after a tab switch")
        XCTAssertFalse(app.navigationBars["Friends"].exists, "Friends popped to its root on a tab switch")

        reselect(app, "Friends", until: app.navigationBars["Friends"])
        XCTAssertFalse(app.backButton.exists, "Tapping Friends again didn't pop its profile")

        app.tapTab("Library")
        reviews.waitOrFail(timeout)
        reselect(app, "Library", until: app.navigationBars["Library"])
        XCTAssertFalse(app.backButton.exists, "Tapping Library again didn't pop both of its screens")
        snapshot(app, "tabs-library-popped")
    }

    /// The selected tab tapped again: first back to its root (where it was scrolled to), then to
    /// the top of the root.
    @MainActor
    func testReselectingTheTabPopsToRootThenScrollsToTop() {
        let app = launch(route: "tab.home")
        let hero = app.homeHero.waitOrFail(timeout, "Home's featured game didn't show")
        XCTAssertTrue(hero.isHittable, "Home didn't start at the top")

        let scroll = app.scrollViews.firstMatch
        scroll.swipeUp(velocity: .slow)
        scroll.swipeUp(velocity: .slow)
        XCTAssertFalse(hero.isHittable, "Two swipes up didn't scroll the featured game away")

        // A catalogue card further down opens its game page.
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Hades, '")).firstMatch
        app.scrollToElement(card, swipes: 3)
        card.tap()
        app.navigationBars["Hades"].waitOrFail(timeout, "The Hades card didn't open its game page")
        snapshot(app, "tabs-home-pushed")

        reselect(app, "Home", until: app.navigationBars["Hydra"])
        XCTAssertFalse(app.navigationBars["Hades"].exists)
        XCTAssertFalse(hero.isHittable, "The tap that popped also scrolled to the top")
        snapshot(app, "tabs-home-popped")

        reselect(app, "Home", until: hero, hittable: true)
        snapshot(app, "tabs-home-top")
    }

    /// The tab bar stays on pushed screens (iOS convention, `TabShell`), and a chat hides it.
    @MainActor
    func testTabBarStaysOnPushesAndHidesInChat() {
        let app = launch(route: "tab.library")
        app.libraryCard("Hades").waitOrFail(timeout).tap()
        app.navigationBars["Hades"].waitOrFail(timeout)
        XCTAssertTrue(app.tab("Library").isHittable, "The tab bar hid on a pushed game page")

        app.tapTab("Friends")
        app.navigationBars["Friends"].waitOrFail(timeout)
        app.buttons["Message Carla"].waitOrFail(timeout).tap()
        app.chatField("Carla").waitOrFail(timeout, "Message Carla didn't open the chat")
        XCTAssertTrue(app.tabBar.waitUntilGone(timeout), "The tab bar still shows in a chat")
        snapshot(app, "tabs-chat-no-bar")

        app.backButton.tap()
        XCTAssertTrue(app.navigationBars["Friends"].waitForExistence(timeout: timeout))
        XCTAssertTrue(app.tab("Friends").waitUntilHittable(timeout), "The tab bar didn't come back after leaving the chat")
    }

    /// Taps the selected tab again until `element` shows (exists, or can be tapped).
    @MainActor
    func reselect(_ app: XCUIApplication, _ tab: String, until element: XCUIElement, hittable: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        func shown(_ wait: TimeInterval) -> Bool {
            hittable ? element.waitUntilHittable(wait) : element.waitForExistence(timeout: wait)
        }
        app.tapTab(tab)
        if shown(3) { return }
        // The bar can still be settling from a minimize the tree didn't report yet: one more tap.
        app.tapTab(tab)
        XCTAssertTrue(shown(timeout), "Tapping \(tab) again didn't get there", file: file, line: line)
    }
}
