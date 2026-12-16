import XCTest

/// Base for Hydra's UI tests. Every test launches the app fresh on its in-memory fakes
/// (`-HydraFakes YES`: signed in, onboarded, seeded with `FakeData`), so tests never share state.
/// The debug flags are the ones `ios/AGENTS.md` lists: `route` is `-HydraRoute` (an `AppRoute`
/// case from `App/DebugRoutes.swift`, or `tab.<name>`), `open` is `-HydraOpen <feature>.<state>`.
class HydraUITestCase: XCTestCase {
    /// How long to wait for a screen, a sheet or a menu to show.
    let timeout: TimeInterval = 10

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    @discardableResult
    func launch(
        route: String? = nil,
        open: String? = nil,
        signedOut: Bool = false,
        offline: Bool = false,
        extra: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        var arguments = ["-HydraFakes", "YES"]
        if let route { arguments += ["-HydraRoute", route] }
        if let open { arguments += ["-HydraOpen", open] }
        if signedOut { arguments += ["-HydraSignedOut", "YES"] }
        if offline { arguments += ["-HydraOffline", "YES"] }
        app.launchArguments = arguments + extra
        app.launch()
        return app
    }

    /// A screenshot kept in the result bundle (`xcresulttool export attachments` copies them out).
    @MainActor
    func snapshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

extension XCUIApplication {
    /// The tab bar's button for a tab, by its title ("Home", "Library", "Friends", "Ranking", "Settings").
    var tabBar: XCUIElement { tabBars.firstMatch }

    func tab(_ title: String) -> XCUIElement { tabBars.buttons[title] }
}

extension XCUIElement {
    /// Waits for the element and fails the test with `message` when it doesn't show.
    @discardableResult
    func waitOrFail(_ timeout: TimeInterval = 10, _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        if !waitForExistence(timeout: timeout) {
            let text = message()
            XCTFail(text.isEmpty ? "\(self) did not appear" : text, file: file, line: line)
        }
        return self
    }
}
