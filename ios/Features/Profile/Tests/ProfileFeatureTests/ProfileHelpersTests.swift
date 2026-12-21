import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import UIKit
import Testing
import HydraData
import HydraModel
import HydraUI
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

    @Test func twoFingersSpreadingZoomAboutTheirCentroid() {
        let step = CropMath.step(
            previous: [CGPoint(x: 90, y: 100), CGPoint(x: 110, y: 100)],
            current: [CGPoint(x: 80, y: 100), CGPoint(x: 120, y: 100)]
        )
        #expect(step == CropGestureStep(pan: .zero, zoom: 2))
        let drag = CropMath.step(previous: [CGPoint(x: 10, y: 10)], current: [CGPoint(x: 15, y: 7)])
        #expect(drag == CropGestureStep(pan: CGSize(width: 5, height: -3), zoom: 1))
        // Both fingers moving together pan by their centroid, not by either finger alone.
        let both = CropMath.step(
            previous: [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0)],
            current: [CGPoint(x: 10, y: 20), CGPoint(x: 110, y: 20)]
        )
        #expect(both == CropGestureStep(pan: CGSize(width: 10, height: 20), zoom: 1))
        #expect(CropMath.step(previous: [.zero], current: [.zero, CGPoint(x: 1, y: 1)]) == .none)
    }

    @Test func liftingAFingerMidPinchKeepsTheZoom() {
        let frame = CGSize(width: 200, height: 200)
        let image = CGSize(width: 1000, height: 1000)
        let minScale = CropMath.minScale(frame: frame, image: image)
        var scale = minScale
        var offset = CropMath.centered(frame: frame, image: image, scale: scale)
        (scale, offset) = CropMath.transformed(
            scale: scale, offset: offset, by: CropGestureStep(pan: .zero, zoom: 2), centroid: CGPoint(x: 100, y: 100),
            frame: frame, image: image, minScale: minScale
        )
        #expect(scale == minScale * 2)
        #expect(offset == CGSize(width: -100, height: -100))
        // One finger lifts; the other drags on from the zoomed picture.
        (scale, offset) = CropMath.transformed(
            scale: scale, offset: offset, by: CropGestureStep(pan: CGSize(width: 30, height: 0), zoom: 1), centroid: CGPoint(x: 150, y: 100),
            frame: frame, image: image, minScale: minScale
        )
        #expect(scale == minScale * 2)
        #expect(offset == CGSize(width: -70, height: -100))
    }

    @Test func zoomStopsAtFiveTimesTheCover() {
        let frame = CGSize(width: 100, height: 100)
        let image = CGSize(width: 500, height: 500)
        let result = CropMath.transformed(
            scale: 0.2, offset: .zero, by: CropGestureStep(pan: .zero, zoom: 100), centroid: .zero, frame: frame, image: image, minScale: 0.2
        )
        #expect(result.scale == 1)
        let out = CropMath.transformed(
            scale: 1, offset: .zero, by: CropGestureStep(pan: .zero, zoom: 0.01), centroid: .zero, frame: frame, image: image, minScale: 0.2
        )
        #expect(out.scale == 0.2)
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
        let decoded = try #require(UIImage(data: cropped.bytes)?.cgImage)
        #expect(decoded.width == 1600 && decoded.height == 400)
        // 8 bits a channel, like Android's ARGB_8888 bitmaps, whatever the screen.
        #expect(decoded.bitsPerComponent == 8)
        #expect(cropRendererFormat(opaque: false).preferredRange == .standard)
        #expect(cropRendererFormat(opaque: true).scale == 1)
    }

    @Test func anOpaquePNGIsSavedAsJPEG() throws {
        let opaque = try #require(drawn(size: CGSize(width: 300, height: 300), opaque: true))
        let png = try #require(UIImage(cgImage: opaque).pngData())
        let decoded = try #require(decodeForCrop(png))
        let cropped = try #require(cropImage(decoded, area: CGRect(x: 0, y: 0, width: 300, height: 300), spec: .avatar))
        #expect(cropped.mimeType == "image/jpeg")
    }

    @Test func aRotatedPhotoIsDecodedUpright() throws {
        // A 200 x 100 picture tagged "rotate 90° clockwise to view", as phone cameras save them.
        let landscape = try #require(drawn(size: CGSize(width: 200, height: 100), opaque: true))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, landscape, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let upright = try #require(decodeForCrop(data as Data))
        #expect(upright.width == 100)
        #expect(upright.height == 200)
    }

    @Test func smallPicturesAreNotScaledUpToDecode() throws {
        let small = try #require(drawn(size: CGSize(width: 640, height: 480), opaque: true))
        let jpeg = try #require(UIImage(cgImage: small).jpegData(compressionQuality: 0.9))
        let decoded = try #require(decodeForCrop(jpeg))
        #expect(decoded.width == 640 && decoded.height == 480)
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
        #expect(formatPercentile(0.4, locale: Locale(identifier: "en")) == "0.4%")
        #expect(formatPercentile(0.4, locale: Locale(identifier: "pt-BR")) == "0,4%")
        #expect(formatPercentile(0) == "0%")
    }

    @Test func sharingSaysWhoseCodeItIs() {
        let mine = FakeData.profile(for: FakeData.me, relation: .myself)
        #expect(shareText(mine) == "Add me on Hydra! My friend code is \(FakeData.me.id)")
        let theirs = FakeData.profile(for: FakeData.ana, relation: .friends)
        #expect(shareText(theirs) == "Ana on Hydra. Friend code: \(FakeData.ana.id)")
    }

    @Test func openingAScreenshotBrowsesFiftyEitherSide() {
        let refs = (0..<200).map { ScreenshotRef(ownerId: "u", screenshotId: "\($0)") }
        guard case let .screenshot(ownerId, screenshotId, browse) = ScreenshotBrowse.route(refs[100], browse: refs) else {
            Issue.record("not a screenshot route"); return
        }
        #expect(ownerId == "u" && screenshotId == "100")
        #expect(browse.first == "u/50")
        #expect(browse.last == "u/150")
        #expect(browse.count == 101)
    }

    @Test func libraryLabels() {
        #expect(ProfileLibrarySort.achievements.label == "Achievements earned")
        #expect(ProfileLibraryPlatform.classics.label == "Classics")
        #expect(SouvenirSort.rarest.label == "Rarest first")
        #expect(ReportReason.sexualContent.label == "Sexual content")
    }
}

struct ProfileTabsLayoutTests {
    @Test func aShortTabGetsRoomForItsRowToReachTheBar() {
        // 675 pt between the bars, the row 500 pt down, 300 pt of content from the row down.
        let filler = ProfileTabsLayout.fillerHeight(viewport: 675, contentHeight: 800, filler: 0, tabsTop: 500)
        #expect(filler == 375)
        // Once added, the same measurements (now including it) keep it as it is.
        #expect(ProfileTabsLayout.fillerHeight(viewport: 675, contentHeight: 1175, filler: 375, tabsTop: 500) == 375)
    }

    @Test func aTallTabNeedsNoFiller() {
        #expect(ProfileTabsLayout.fillerHeight(viewport: 675, contentHeight: 3000, filler: 0, tabsTop: 500) == 0)
        // A tab that grew past the viewport drops the filler it had.
        #expect(ProfileTabsLayout.fillerHeight(viewport: 675, contentHeight: 3375, filler: 375, tabsTop: 500) == 0)
    }

    @Test func theFillerWaitsForMeasurements() {
        #expect(ProfileTabsLayout.fillerHeight(viewport: 0, contentHeight: 800, filler: 12, tabsTop: 500) == 12)
        #expect(ProfileTabsLayout.fillerHeight(viewport: 675, contentHeight: 800, filler: 12, tabsTop: 0) == 12)
    }

    @Test func theRowIsStuckOnceItSlidesUnderTheBar() {
        #expect(!ProfileTabsLayout.stuck(scrolled: 0, tabsTop: 500))
        // Landed right under the bar is not stuck yet, as on Android.
        #expect(!ProfileTabsLayout.stuck(scrolled: 500, tabsTop: 500))
        #expect(ProfileTabsLayout.stuck(scrolled: 501, tabsTop: 500))
        // No row (a private profile) never sticks.
        #expect(!ProfileTabsLayout.stuck(scrolled: 900, tabsTop: 0))
    }
}

struct ProfileTextLimitTests {
    @Test func lengthsCountLikeAndroid() {
        #expect("Ana".utf16Length == 3)
        // An emoji is two UTF-16 code units in Kotlin's `length`, and on the API.
        #expect("🎮".utf16Length == 2)
        #expect("Ana🎮".utf16Length == 5)
    }

    @Test func clampingKeepsWholeCharacters() {
        let name = String(repeating: "a", count: 49) + "🎮"
        // 51 code units: the emoji doesn't fit in 50, and isn't cut in half.
        #expect(name.prefix(utf16Units: 50) == String(repeating: "a", count: 49))
        #expect("short".prefix(utf16Units: 50) == "short")
        let report = String(repeating: "é", count: 300)
        #expect(report.prefix(utf16Units: 255).utf16Length == 255)
    }
}

/// The tab swipe and iOS 26's full-width back swipe split rightward drags: a drag towards a tab
/// that exists switches, towards none it's left to the back swipe.
struct TabSwipeRuleTests {
    @Test func aRightwardDragOnALaterTabSwitchesBack() {
        #expect(TabSwipeRule.begins(tab: .reviews, vx: 400, vy: 20, rightToLeft: false))
        #expect(TabSwipeRule.begins(tab: .gallery, vx: 400, vy: 20, rightToLeft: false))
    }

    @Test func aRightwardDragOnTheFirstTabIsLeftToTheBackSwipe() {
        #expect(!TabSwipeRule.begins(tab: .library, vx: 400, vy: 20, rightToLeft: false))
        #expect(TabSwipeRule.begins(tab: .library, vx: -400, vy: 20, rightToLeft: false), "left still moves on")
    }

    @Test func aLeftwardDragOnTheLastTabDoesNothing() {
        #expect(!TabSwipeRule.begins(tab: .gallery, vx: -400, vy: 0, rightToLeft: false))
    }

    @Test func aMostlyVerticalDragScrolls() {
        #expect(!TabSwipeRule.begins(tab: .reviews, vx: 100, vy: 300, rightToLeft: false))
        #expect(!TabSwipeRule.begins(tab: .reviews, vx: 0, vy: 0, rightToLeft: false))
    }

    @Test func rightToLeftMirrorsTheDirections() {
        #expect(!TabSwipeRule.begins(tab: .library, vx: -400, vy: 0, rightToLeft: true), "back is leftward in RTL")
        #expect(TabSwipeRule.begins(tab: .library, vx: 400, vy: 0, rightToLeft: true))
        #expect(TabSwipeRule.step(dx: 120, dy: 0, rightToLeft: true) == 1)
    }

    @Test func aFinishedDragStepsOnlyPastTheDistanceAndMostlySideways() {
        #expect(TabSwipeRule.step(dx: -ProfileLayout.tabSwipeDistance, dy: 0, rightToLeft: false) == 1)
        #expect(TabSwipeRule.step(dx: 200, dy: 30, rightToLeft: false) == -1)
        #expect(TabSwipeRule.step(dx: 60, dy: 0, rightToLeft: false) == nil)
        #expect(TabSwipeRule.step(dx: 120, dy: 80, rightToLeft: false) == nil)
    }
}
