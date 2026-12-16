import XCTest

/// Onboarding (`-HydraOnboarded NO`, signed out): three steps under a header with Back, the step
/// dots and Skip. The intro splash plays first and holds the pager still.
final class OnboardingUITests: HydraUITestCase {
    private let titles = ["Your library, in your pocket", "Play along with friends", "Sign in to Hydra"]

    @MainActor
    private func dot(_ app: XCUIApplication, _ step: Int) -> XCUIElement {
        app.buttons["Step \(step) of 3"]
    }

    @MainActor
    private func onStep(_ app: XCUIApplication, _ step: Int, timeout: TimeInterval = 5) -> Bool {
        Flow.until(timeout) { dot(app, step).isSelected && Flow.labelled(app.staticTexts, beginsWith: titles[step - 1]).exists }
    }

    @MainActor
    private func openOnboarding() -> XCUIApplication {
        let app = launch(signedOut: true, extra: ["-HydraOnboarded", "NO"])
        XCTAssertTrue(dot(app, 1).waitForExistence(timeout: timeout), "Onboarding didn't show")
        // The splash (2.3 s) and the step's entrance (to 4.1 s) take touches away from the pager.
        Flow.pause(4.5)
        XCTAssertTrue(onStep(app, 1), "Onboarding didn't start on step 1")
        return app
    }

    @MainActor
    func testSwipePagerForwardAndBack() {
        let app = openOnboarding()
        app.swipeLeft()
        XCTAssertTrue(onStep(app, 2), "Swiping left didn't reach step 2")
        app.swipeLeft()
        XCTAssertTrue(onStep(app, 3), "Swiping left didn't reach step 3")
        snapshot(app, "onboarding-swiped-step3")
        app.swipeRight()
        XCTAssertTrue(onStep(app, 2), "Swiping right didn't go back to step 2")
        app.swipeRight()
        XCTAssertTrue(onStep(app, 1), "Swiping right didn't go back to step 1")
    }

    @MainActor
    func testStepDotsJump() {
        let app = openOnboarding()
        dot(app, 3).tap()
        XCTAssertTrue(onStep(app, 3), "The third dot didn't jump to step 3")
        dot(app, 2).tap()
        XCTAssertTrue(onStep(app, 2), "The second dot didn't jump to step 2")
        snapshot(app, "onboarding-dot-step2")
        dot(app, 1).tap()
        XCTAssertTrue(onStep(app, 1), "The first dot didn't jump back to step 1")
    }

    @MainActor
    func testSkipGoesToSignIn() {
        let app = openOnboarding()
        app.buttons["Skip"].tap()
        XCTAssertTrue(onStep(app, 3), "Skip didn't go to the sign-in step")
        XCTAssertTrue(Flow.until { !app.buttons["Skip"].exists }, "Skip still shows on the last step")
        XCTAssertTrue(app.buttons["Sign in"].exists, "The last step has no Sign in")
        XCTAssertTrue(app.buttons["Back"].exists, "The last step has no Back")
        snapshot(app, "onboarding-skipped")
        app.buttons["Back"].tap()
        XCTAssertTrue(onStep(app, 2), "Back didn't go to step 2")
    }

    @MainActor
    func testLegalLinkOpensTheBrowser() {
        let app = openOnboarding()
        app.buttons["Skip"].tap()
        XCTAssertTrue(onStep(app, 3))
        let terms = app.links["Terms of use"].exists ? app.links["Terms of use"] : app.buttons["Terms of use"]
        terms.waitOrFail(timeout, "No Terms of use link")
        terms.tap()

        // Android hands the URL to the system browser (`LocalUriHandler.openUri`); iOS opens
        // Safari, or an in-app Safari sheet. Either is the browser showing.
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        let opened = safari.wait(for: .runningForeground, timeout: timeout) || app.webViews.firstMatch.waitForExistence(timeout: 2)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "onboarding-legal-browser"
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(opened, "Terms of use opened no browser")
        if safari.state == .runningForeground { safari.terminate() }
    }
}
