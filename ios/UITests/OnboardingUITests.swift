import XCTest

final class OnboardingUITests: HydraUITestCase {
    private let titles = ["Your library,", "Play along", "Sign in"]

    @MainActor
    private func indicator(_ app: XCUIApplication, _ step: Int) -> XCUIElement {
        app.descendants(matching: .any)["Step \(step) of 3"]
    }

    @MainActor
    private func onStep(_ app: XCUIApplication, _ step: Int, timeout: TimeInterval = 5) -> Bool {
        Flow.until(timeout) { indicator(app, step).exists && Flow.labelled(app.staticTexts, beginsWith: titles[step - 1]).exists }
    }

    @MainActor
    private func openOnboarding() -> XCUIApplication {
        let app = launch(signedOut: true, extra: ["-HydraOnboarded", "NO"])
        XCTAssertTrue(onStep(app, 1, timeout: timeout + 5), "Onboarding didn't reach step 1 after the splash")
        Flow.pause(0.8)
        return app
    }

    @MainActor
    func testSwipeStepsForwardAndBack() {
        let app = openOnboarding()
        app.swipeLeft()
        XCTAssertTrue(onStep(app, 2), "Swiping left didn't reach step 2")
        app.swipeLeft()
        XCTAssertTrue(onStep(app, 3), "Swiping left didn't reach step 3")
        snapshot(app, "onboarding-swiped-step3")
        app.swipeLeft()
        XCTAssertTrue(onStep(app, 3), "Swiping past the last step moved off it")
        app.swipeRight()
        XCTAssertTrue(onStep(app, 2), "Swiping right didn't go back to step 2")
        app.swipeRight()
        XCTAssertTrue(onStep(app, 1), "Swiping right didn't go back to step 1")
    }

    @MainActor
    func testContinueWalksToSignIn() {
        let app = openOnboarding()
        app.buttons["Continue"].tap()
        XCTAssertTrue(onStep(app, 2), "Continue didn't go to step 2")
        snapshot(app, "onboarding-continue-step2")
        app.buttons["Continue"].tap()
        XCTAssertTrue(onStep(app, 3), "Continue didn't go to step 3")
        XCTAssertTrue(Flow.until { app.buttons["Sign in"].exists && !app.buttons["Continue"].exists }, "The last step doesn't offer Sign in")
        XCTAssertTrue(Flow.labelled(app.staticTexts, beginsWith: "Opens ").exists, "The sign-in note is missing")
    }

    @MainActor
    func testSkipGoesToSignIn() {
        let app = openOnboarding()
        XCTAssertFalse(app.buttons["Back"].exists, "Step 1 shows Back")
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
        Flow.pause(0.6)
        let terms = app.links["Terms of use"].exists ? app.links["Terms of use"] : app.buttons["Terms of use"]
        terms.waitOrFail(timeout, "No Terms of use link")
        terms.tap()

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
