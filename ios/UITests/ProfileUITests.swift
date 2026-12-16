import XCTest

/// Profiles on the fakes: yours (`-HydraRoute myProfile`, on the Settings tab) and Ana's, a friend
/// (`-HydraRoute profile`, on the Friends tab).
final class ProfileUITests: HydraUITestCase {
    /// The profile's Library / Reviews / Gallery tab whose title starts with `title` ("Gallery 2").
    @MainActor
    private func profileTab(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        Flow.labelled(app.segmentedControls.buttons, beginsWith: title)
    }

    @MainActor
    private func selected(_ app: XCUIApplication, _ title: String) -> Bool {
        Flow.until(5) { profileTab(app, title).isSelected }
    }

    /// A quick sideways drag across the middle of the screen, clear of the edges.
    @MainActor
    private func swipeContent(_ app: XCUIApplication, towardsNext: Bool, y: CGFloat = 0.45) {
        let (from, to): (CGFloat, CGFloat) = towardsNext ? (0.85, 0.05) : (0.15, 0.95)
        Flow.drag(app, from: CGVector(dx: from, dy: y), to: CGVector(dx: to, dy: y), hold: 0.01)
    }

    @MainActor
    func testSwipeLeftOverTheLibraryMovesToReviews() {
        // `profile.library` scrolls the tabs up under the bar, so the games fill the screen.
        let app = launch(route: "myProfile", open: "profile.library")
        profileTab(app, "Library").waitOrFail(timeout, "No profile tabs")
        app.otherElements["Hades, 15 hours played, 12 of 49 achievements"].waitOrFail(timeout, "The Library tab's games never showed")
        Flow.pause(1.5)
        XCTAssertTrue(profileTab(app, "Library").isSelected)

        swipeContent(app, towardsNext: true)
        XCTAssertTrue(selected(app, "Reviews"), "Swiping left over Library's games didn't move to Reviews")
        XCTAssertTrue(app.navigationBars["Player One"].exists, "The swipe opened something instead")
        XCTAssertTrue(app.staticTexts["No reviews yet"].waitForExistence(timeout: timeout), "Reviews isn't showing")
        snapshot(app, "profile-swiped-reviews")
    }

    @MainActor
    func testSwipeRightOverAReviewCardGoesBackToLibrary() {
        continueAfterFailure = true
        // Ana: no games, one review, one souvenir. `profile.reviews` opens on Reviews with the tabs
        // under the bar, so her review card sits right under them.
        let app = launch(route: "profile", open: "profile.reviews")
        let body = app.staticTexts["Best open world I have ever played."]
        body.waitOrFail(timeout, "Ana's review never showed")
        XCTAssertTrue(selected(app, "Reviews"), "The profile didn't open on Reviews")
        Flow.pause(1.5)
        snapshot(app, "profile-review-card")
        let y = body.frame.midY / app.windows.firstMatch.frame.height

        // Android's swipe sits on the whole LazyColumn and consumes the drag (`Modifier.tabSwipe`),
        // so it switches tabs over a card and never clicks it.
        swipeContent(app, towardsNext: false, y: y)
        XCTExpectFailure("Profile: swiping right over a review card doesn't go to the previous tab") {
            XCTAssertTrue(selected(app, "Library"), "Swiping right over the review didn't go back to Library")
        }
        snapshot(app, "profile-review-swiped-right")
    }

    @MainActor
    func testSwipeOverTheBlankUnderAShortTab() {
        // Ana's library is empty: "Hmmm… nothing here", then blank space down to the tab bar.
        let app = launch(route: "profile", open: "profile.library")
        profileTab(app, "Library").waitOrFail(timeout, "No profile tabs")
        XCTAssertTrue(app.staticTexts["Hmmm… nothing here"].waitForExistence(timeout: timeout), "Ana's library isn't the empty state")
        Flow.pause(1.5)
        swipeContent(app, towardsNext: true, y: 0.75)
        snapshot(app, "profile-swipe-blank")
        // Android puts the swipe on the whole LazyColumn (`Modifier.tabSwipe`), so it works anywhere
        // on the page; here it's only on the tab's content, not the filler under it.
        XCTExpectFailure("Profile: tab swipe works only over the tab's own content, not the blank filler under a short tab (Android: anywhere on the page)")
        XCTAssertTrue(selected(app, "Reviews"), "Swiping left over the blank under an empty Library didn't move to Reviews")
    }

    @MainActor
    func testOverflowMenuBlockAsksFirst() {
        let app = launch(route: "profile")
        let more = app.scrollViews.buttons["More options"].firstMatch
        more.waitOrFail(timeout, "No More options on a friend's profile")
        more.tap()
        for item in ["Share profile", "Copy friend code", "Report profile", "Undo friendship", "Block user"] {
            XCTAssertNotNil(Flow.hittable(app.buttons.matching(Flow.predicate("label BEGINSWITH %@", item)), timeout: 3), "The menu has no \(item)")
        }
        snapshot(app, "profile-menu")
        Flow.tapButton(app, "Block user")

        XCTAssertTrue(app.staticTexts["Block Ana?"].waitForExistence(timeout: timeout), "No block confirmation")
        XCTAssertTrue(app.staticTexts["This will block Ana"].exists, "The confirmation lost its message")
        snapshot(app, "profile-block-confirm")
        Flow.tapButton(app, "Block user")
        XCTAssertTrue(app.staticTexts["User blocked successfully"].waitForExistence(timeout: timeout), "No toast after blocking")
    }

    @MainActor
    func testEditSheetSettingsLinkSwitchesToSettings() {
        // From Home, so the link has another tab to switch to.
        let app = launch()
        app.buttons["Your profile"].waitOrFail(timeout).tap()
        let edit = app.buttons["Edit profile"]
        edit.waitOrFail(timeout, "Your profile has no Edit profile")
        edit.tap()
        XCTAssertTrue(app.staticTexts["Edit profile"].waitForExistence(timeout: timeout), "The edit sheet didn't open")
        XCTAssertTrue(app.textFields["Display name"].exists || app.textFields.firstMatch.exists, "The edit sheet has no name field")
        snapshot(app, "profile-edit-sheet")

        let hint = Flow.labelled(app.staticTexts, beginsWith: "Who can see your profile is set in")
        XCTAssertTrue(hint.waitForExistence(timeout: timeout), "No privacy hint in the edit sheet")
        let link = hint.links["Settings"]
        XCTAssertTrue(link.exists, "\"Settings\" in the hint isn't a link")
        if link.frame.width > 0 {
            link.tap()
        } else {
            // The link comes with an empty frame (interpolated into the hint's Text), so tap
            // where the word is drawn: the end of the line.
            hint.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertTrue(Flow.until { app.tab("Settings").isSelected }, "The Settings link didn't switch to the Settings tab")
        XCTAssertFalse(app.staticTexts["Edit profile"].exists, "The edit sheet stayed open")
        XCTAssertTrue(app.buttons["Privacy"].waitForExistence(timeout: timeout), "The Settings list isn't showing")
        snapshot(app, "profile-edit-settings-link")
    }

    @MainActor
    func testOwnFriendsViewAllSwitchesToFriends() {
        let app = launch(route: "myProfile", open: "profile.friends")
        let viewAll = app.buttons["View all"]
        viewAll.waitOrFail(timeout, "No View all on your own friends row")
        Flow.scrollTo(viewAll, in: app.scrollViews.firstMatch)
        snapshot(app, "profile-friends-row")
        viewAll.tap()
        XCTAssertTrue(Flow.until { app.tab("Friends").isSelected }, "View all didn't switch to the Friends tab")
        XCTAssertTrue(app.navigationBars["Friends"].waitForExistence(timeout: timeout), "The Friends screen isn't showing")
        snapshot(app, "profile-view-all-friends")
    }

    @MainActor
    func testLongPressGameOpensItsActions() {
        let app = launch(route: "myProfile", open: "profile.library")
        let witcher = app.otherElements["The Witcher 3: Wild Hunt, 90 hours played, 40 of 78 achievements"]
        witcher.waitOrFail(timeout, "The Library tab's games never showed")
        Flow.pause(1)
        witcher.press(forDuration: 1)
        XCTAssertTrue(app.buttons["Game details"].waitForExistence(timeout: timeout), "Long-pressing a game didn't open its actions")
        XCTAssertTrue(app.buttons["Pin to profile"].exists || app.buttons["Unpin from profile"].exists, "No pin action")
        let wasFavorite = app.buttons["Remove from favorites"].exists
        XCTAssertTrue(wasFavorite || app.buttons["Add to favorites"].exists, "No favourite action")
        snapshot(app, "profile-game-actions")

        // The favourite action closes the sheet and flips, as a second long press shows.
        app.buttons[wasFavorite ? "Remove from favorites" : "Add to favorites"].tap()
        XCTAssertTrue(Flow.until { !app.buttons["Game details"].exists }, "The actions sheet stayed open")
        Flow.pause(0.5)
        witcher.press(forDuration: 1)
        XCTAssertTrue(
            app.buttons[wasFavorite ? "Add to favorites" : "Remove from favorites"].waitForExistence(timeout: timeout),
            "The favourite action didn't change the game"
        )
    }
}
