import XCTest

/// The app launches on its fakes, shows the tab bar, and a tab tap switches tabs.
final class SmokeUITests: HydraUITestCase {
    @MainActor
    func testLaunchShowsTabBarAndLibraryTabOpens() {
        let app = launch()
        XCTAssertTrue(app.tabBar.waitForExistence(timeout: timeout), "The tab bar never showed")
        for title in ["Home", "Library", "Friends", "Settings"] {
            XCTAssertTrue(app.tab(title).exists, "No \(title) tab")
        }
        snapshot(app, "smoke-home")

        app.tab("Library").tap()
        XCTAssertTrue(app.tab("Library").isSelected, "Library didn't become the selected tab")
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: timeout), "The Library screen didn't show")
        snapshot(app, "smoke-library")
    }
}
