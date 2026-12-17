import Testing
import UIKit
import HydraModel
@testable import HydraUI

@MainActor @Suite(.serialized) struct OrientationLockTests {
    @Test func unlocksUntilResetAndAsksTheScenesEachTime() {
        var applied: [UIInterfaceOrientationMask] = []
        let original = OrientationLock.apply
        OrientationLock.apply = { applied.append($0) }
        defer {
            OrientationLock.apply = original
            OrientationLock.reset()
        }
        #expect(OrientationLock.mask == .portrait)
        #expect(OrientationLock.supported(for: .phone) == .portrait)

        OrientationLock.allow(.allButUpsideDown)
        #expect(OrientationLock.supported(for: .phone) == .allButUpsideDown)
        OrientationLock.allow(.allButUpsideDown)
        OrientationLock.reset()
        #expect(OrientationLock.mask == .portrait)
        #expect(applied == [.allButUpsideDown, .portrait])
    }

    @Test func iPadAlwaysTurns() {
        #expect(OrientationLock.supported(for: .pad) == .all)
    }
}

@Suite struct ScreenshotBrowseTests {
    @Test func keysAreOwnerSlashScreenshot() {
        let ref = ScreenshotRef(ownerId: "u1", screenshotId: "s/2")
        #expect(ScreenshotBrowse.key(ref) == "u1/s/2")
        #expect(ScreenshotBrowse.ref("u1/s/2") == ref)
        // Kotlin's substringBefore/After return the whole key without a delimiter.
        #expect(ScreenshotBrowse.ref("abc") == ScreenshotRef(ownerId: "abc", screenshotId: "abc"))
    }

    /// Android's `subList(max(0, i - 50), min(n, i + 51))`, empty when the key is missing.
    @Test func aroundKeepsFiftyEitherSide() {
        let keys = (0..<200).map { "u/\($0)" }
        #expect(ScreenshotBrowse.around(keys, "u/100") == Array(keys[50...150]))
        #expect(ScreenshotBrowse.around(keys, "u/3") == Array(keys[0...53]))
        #expect(ScreenshotBrowse.around(keys, "u/199") == Array(keys[149...199]))
        #expect(ScreenshotBrowse.around(keys, "u/missing").isEmpty)
        #expect(ScreenshotBrowse.around([], "u/1").isEmpty)
    }

    @Test func routesCarryTheTrimmedKeys() {
        let refs = (0..<3).map { ScreenshotRef(ownerId: "u", screenshotId: "\($0)") }
        #expect(ScreenshotBrowse.route(refs[1], browse: refs) == .screenshot(ownerId: "u", screenshotId: "1", browse: ["u/0", "u/1", "u/2"]))
        #expect(ScreenshotBrowse.route(refs[1]) == .screenshot(ownerId: "u", screenshotId: "1", browse: []))
        #expect(ScreenshotBrowse.route(refs[2], browseKeys: ["u/0", "u/1", "u/2"]) == .screenshot(ownerId: "u", screenshotId: "2", browse: ["u/0", "u/1", "u/2"]))
    }
}
