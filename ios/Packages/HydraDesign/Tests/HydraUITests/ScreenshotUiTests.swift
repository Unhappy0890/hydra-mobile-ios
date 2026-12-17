import Foundation
import Testing
import UIKit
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

    /// The author chip's avatar was a bare image: black for someone with no picture. It's the
    /// shared avatar now, on the user's colour while the seeded picture loads.
    @MainActor @Test func anAuthorWithNoPictureGetsTheirColourNotABlackTile() throws {
        var owner = FakeData.screenshots[0].owner
        owner.avatarUrl = nil
        let renderer = ImageRenderer(content: ScreenshotAuthorChip(owner: owner))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        // The avatar starts 2 pt in and is centred in the 24 pt chip.
        let middle = Int(2 + ScreenshotAuthorChip.avatarSize / 2)
        let pixel = try #require(Self.pixel(image, x: middle, y: image.height / 2))
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(avatarColor(owner)).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        #expect(abs(pixel.red - red) < 0.06 && abs(pixel.green - green) < 0.06 && abs(pixel.blue - blue) < 0.06,
                "\(pixel) should be the avatar colour \((red, green, blue))")
    }

    /// One pixel of `image` in sRGB, from the top left.
    private static func pixel(_ image: CGImage, x: Int, y: Int) -> (red: CGFloat, green: CGFloat, blue: CGFloat)? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
            return true
        }
        guard drawn else { return nil }
        return (CGFloat(bytes[0]) / 255, CGFloat(bytes[1]) / 255, CGFloat(bytes[2]) / 255)
    }
}
