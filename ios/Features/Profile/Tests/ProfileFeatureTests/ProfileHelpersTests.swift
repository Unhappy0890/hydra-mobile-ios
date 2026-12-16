import Foundation
import CoreGraphics
import UIKit
import Testing
import HydraData
import HydraModel
@testable import ProfileFeature

struct ProfileGalleryTests {
    private func souvenir(_ id: String, at time: Int64, game: Game = FakeData.hades) -> Souvenir {
        var souvenir = FakeProfileRepository.sampleSouvenir
        souvenir.id = id
        souvenir.capturedAt = time
        souvenir.game = FakeData.summary(game)
        return souvenir
    }

    private func screenshot(_ id: String, at time: Int64) -> Screenshot {
        var shot = FakeData.screenshots[0]
        shot.id = id
        shot.capturedAt = time
        return shot
    }

    @Test func mergingOrdersByCaptureTimeNewestFirst() {
        let items = mergeGallery(
            souvenirs: [souvenir("a", at: 30), souvenir("b", at: 10)], moreSouvenirs: false,
            screenshots: [screenshot("x", at: 20)], moreScreenshots: false
        )
        #expect(items.map(\.key) == ["souvenir-a", "screenshot-x", "souvenir-b"])
    }

    @Test func aSourceWithMorePagesCutsOffWhatsOlderThanItsLast() {
        // Souvenirs have more after 20, so the screenshot at 10 waits for them.
        let items = mergeGallery(
            souvenirs: [souvenir("a", at: 40), souvenir("b", at: 20)], moreSouvenirs: true,
            screenshots: [screenshot("x", at: 30), screenshot("y", at: 10)], moreScreenshots: false
        )
        #expect(items.map(\.key) == ["souvenir-a", "screenshot-x", "souvenir-b"])
    }

    @Test func allSkipsSouvenirsWhenTheyAreNotInRecentOrder() {
        let souvenirs = ProfileSouvenirsState(sort: .rarest, souvenirs: [souvenir("a", at: 40)], total: 1)
        let screenshots = ProfileScreenshotsState(screenshots: [screenshot("x", at: 30)], total: 1, loaded: true)
        let items = galleryItems(filter: .all, souvenirs: souvenirs, screenshots: screenshots, groupByGame: false)
        #expect(items.map(\.key) == ["screenshot-x"])
    }

    @Test func souvenirsGroupByGameInOrderOfTheirFirst() {
        let list = [souvenir("a", at: 40, game: FakeData.hades), souvenir("b", at: 30, game: FakeData.celeste), souvenir("c", at: 20, game: FakeData.hades)]
        let souvenirs = ProfileSouvenirsState(souvenirs: list, total: 3)
        let grouped = galleryItems(filter: .souvenirs, souvenirs: souvenirs, screenshots: ProfileScreenshotsState(), groupByGame: true)
        #expect(grouped.map(\.key) == ["souvenir-a", "souvenir-c", "souvenir-b"])
        let flat = galleryItems(filter: .souvenirs, souvenirs: souvenirs, screenshots: ProfileScreenshotsState(), groupByGame: false)
        #expect(flat.map(\.key) == ["souvenir-a", "souvenir-b", "souvenir-c"])
    }

    @Test func screenshotGameLabels() {
        #expect(screenshotGameLabel(nil) == "All games")
        let game = ScreenshotGameFilter(shop: "steam", objectId: "1145360", title: "Hades", iconUrl: nil, count: 4)
        #expect(screenshotGameLabel(game) == "Hades (4)")
        let custom = ScreenshotGameFilter(shop: "custom", objectId: nil, title: nil, iconUrl: nil, count: 2)
        #expect(screenshotGameLabel(custom) == "Custom games (2)")
    }
}

struct ImageCropTests {
    @Test func theFrameFitsTheStageLessItsMargin() {
        let banner = CropMath.frame(stage: CGSize(width: 400, height: 600), margin: 24, aspect: CropSpec.banner.aspect)
        #expect(banner.width == 352)
        #expect(banner.height == 88)
        #expect(banner.midX == 200)
        #expect(banner.midY == 300)
        let avatar = CropMath.frame(stage: CGSize(width: 400, height: 300), margin: 24, aspect: 1)
        #expect(avatar.width == 252)
        #expect(avatar.height == 252)
    }

    @Test func theImageAlwaysCoversTheFrame() {
        let frame = CGSize(width: 200, height: 100)
        let image = CGSize(width: 1000, height: 1000)
        let scale = CropMath.minScale(frame: frame, image: image)
        #expect(scale == 0.2)
        let centered = CropMath.centered(frame: frame, image: image, scale: scale)
        #expect(centered == CGSize(width: 0, height: -50))
        // Dragged too far either way, it stops at the edges.
        #expect(CropMath.clamped(CGSize(width: 40, height: 40), frame: frame, image: image, scale: scale) == CGSize(width: 0, height: 0))
        #expect(CropMath.clamped(CGSize(width: -40, height: -400), frame: frame, image: image, scale: scale) == CGSize(width: 0, height: -100))
    }

    @Test func pinchingZoomsAroundItsCentre() {
        let zoomed = CropMath.zoomed(.zero, scale: 1, next: 2, anchor: CGPoint(x: 50, y: 50), pan: .zero)
        #expect(zoomed == CGSize(width: -50, height: -50))
        let panned = CropMath.zoomed(.zero, scale: 1, next: 1, anchor: .zero, pan: CGSize(width: -10, height: 5))
        #expect(panned == CGSize(width: -10, height: 5))
    }

    @Test func theCropAreaIsInImagePixels() {
        let area = CropMath.area(offset: CGSize(width: -20, height: -10), scale: 0.5, frame: CGSize(width: 100, height: 50))
        #expect(area == CGRect(x: 40, y: 20, width: 200, height: 100))
        let clipped = CropMath.pixelRect(CGRect(x: -3.4, y: 10.6, width: 500, height: 80), in: CGSize(width: 300, height: 60))
        #expect(clipped == CGRect(x: 0, y: 11, width: 300, height: 49))
    }

    @Test func croppingSavesTheSpecsSize() throws {
        let image = try #require(drawn(size: CGSize(width: 800, height: 400), opaque: true))
        let cropped = try #require(cropImage(image, area: CGRect(x: 0, y: 0, width: 400, height: 400), spec: .avatar))
        #expect(cropped.mimeType == "image/jpeg")
        let decoded = try #require(UIImage(data: cropped.bytes)?.cgImage)
        #expect(decoded.width == 512)
        #expect(decoded.height == 512)
    }

    @Test func transparentPicturesStayPNG() throws {
        let image = try #require(drawn(size: CGSize(width: 64, height: 64), opaque: false))
        let cropped = try #require(cropImage(image, area: CGRect(x: 0, y: 0, width: 64, height: 16), spec: .banner))
        #expect(cropped.mimeType == "image/png")
    }

    @Test func pickedPicturesAreDecodedOrRefused() throws {
        #expect(isFailure(preparePicked(nil, mimeType: "image/png", target: .avatar), .unreadable))
        #expect(isFailure(preparePicked(Data([1, 2, 3]), mimeType: nil, target: .avatar), .unreadable))
        #expect(isFailure(preparePicked(Data([1, 2, 3]), mimeType: "image/png", target: .avatar), .unreadable))

        let gif = Data(count: 16)
        if case let .upload(bytes, mimeType) = preparePicked(gif, mimeType: "image/gif", target: .avatar) {
            #expect(bytes == gif)
            #expect(mimeType == "image/gif")
        } else {
            Issue.record("A small GIF uploads as is")
        }
        let bigGif = Data(count: ProfileImageLimits.avatarBytes + 1)
        #expect(isFailure(preparePicked(bigGif, mimeType: "image/gif", target: .avatar), .tooLarge))

        let wide = try #require(drawn(size: CGSize(width: 3000, height: 1000), opaque: true))
        let png = try #require(UIImage(cgImage: wide).pngData())
        guard case let .crop(image) = preparePicked(png, mimeType: "image/png", target: .banner) else {
            Issue.record("A PNG goes to the crop")
            return
        }
        #expect(max(image.width, image.height) == 2048)
    }

    private func isFailure(_ picked: PickedImage, _ result: ProfileEditResult) -> Bool {
        if case let .failed(actual) = picked { actual == result } else { false }
    }

    private func drawn(size: CGSize, opaque: Bool) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: size.width / 2, height: size.height))
        }.cgImage
    }
}

struct ProfileFormattingTests {
    @Test func percentilesKeepOneDecimalBelowOne() {
        #expect(formatPercentile(5) == "5%")
        #expect(formatPercentile(0.4) == "0.4%")
        #expect(formatPercentile(0) == "0%")
    }

    @Test func sharingSaysWhoseCodeItIs() {
        let mine = FakeData.profile(for: FakeData.me, relation: .myself)
        #expect(shareText(mine) == "Add me on Hydra! My friend code is \(FakeData.me.id)")
        let theirs = FakeData.profile(for: FakeData.ana, relation: .friends)
        #expect(shareText(theirs) == "Ana on Hydra. Friend code: \(FakeData.ana.id)")
    }

    @Test func browsingKeepsFiftyScreenshotsEitherSide() {
        let keys = (0..<200).map { "u/\($0)" }
        let window = ScreenshotBrowse.around(keys, "u/100")
        #expect(window.first == "u/50")
        #expect(window.last == "u/150")
        #expect(window.count == 101)
        #expect(ScreenshotBrowse.around(keys, "u/3").first == "u/0")
        #expect(ScreenshotBrowse.around(keys, "missing").isEmpty)
    }

    @Test func libraryLabels() {
        #expect(ProfileLibrarySort.achievements.label == "Achievements earned")
        #expect(ProfileLibraryPlatform.classics.label == "Classics")
        #expect(SouvenirSort.rarest.label == "Rarest first")
        #expect(ReportReason.sexualContent.label == "Sexual content")
    }
}
