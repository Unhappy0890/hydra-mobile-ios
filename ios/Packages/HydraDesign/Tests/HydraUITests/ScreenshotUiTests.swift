import Foundation
import Testing
import HydraModel
import HydraData
import SwiftUI
@testable import HydraUI

@Suite struct ScreenshotUiTests {
    @Test func cacheKeysDropTheQuery() {
        #expect(screenshotImageCacheKey("https://cdn/s/1.jpg?sig=abc&exp=1") == "https://cdn/s/1.jpg")
        #expect(screenshotImageCacheKey("https://cdn/s/1.jpg") == "https://cdn/s/1.jpg")
        #expect(screenshotImageCacheKey("?only") == "")
    }

    @Test func gameTitles() {
        var shot = FakeData.screenshots[0]
        shot.game.title = "Hades"
        #expect(screenshotGameTitle(shot) == "Hades")
        shot.game.title = nil
        shot.game.isCustom = true
        #expect(screenshotGameTitle(shot) == "Custom game")
        shot.game.isCustom = false
        #expect(screenshotGameTitle(shot) == "Unknown game")
    }

    @Test func visibilityBadgesAreForYourOwnNonPublicShots() {
        var shot = FakeData.screenshots[0]
        shot.isMine = true
        shot.visibility = .private
        #expect(screenshotVisibilityBadge(shot)?.label == "Only me")
        shot.visibility = .friendsOnly
        #expect(screenshotVisibilityBadge(shot)?.label == "Friends only")
        shot.visibility = .public
        #expect(screenshotVisibilityBadge(shot) == nil)
        shot.visibility = .private
        shot.isMine = false
        #expect(screenshotVisibilityBadge(shot) == nil)
    }

    @MainActor @Test func spoilersStayHiddenUntilRevealed() {
        var shown = false
        let binding = Binding(get: { shown }, set: { shown = $0 })
        var shot = FakeData.screenshots[1]
        shot.isSpoiler = true
        let reveal = ScreenshotReveal(shot, spoilerShown: binding)
        #expect(reveal.hidden)
        reveal.reveal()
        #expect(shown)
        #expect(!ScreenshotReveal(shot, spoilerShown: binding).hidden)
        shot.isSpoiler = false
        shown = false
        #expect(!ScreenshotReveal(shot, spoilerShown: binding).hidden)
    }
}
