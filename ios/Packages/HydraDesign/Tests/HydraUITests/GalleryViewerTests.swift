import Foundation
import Testing
import HydraModel
import HydraData
@testable import HydraUI

@Suite struct GalleryViewerTests {
    private let souvenir = SocialPreviews.souvenir()
    private var screenshot: Screenshot { FakeData.screenshots[0] }

    @Test func keysTellTheKindsApart() {
        #expect(GalleryItem.souvenir(souvenir).key == "souvenir-sv-1")
        #expect(GalleryItem.screenshot(screenshot).key == "screenshot-\(screenshot.id)")
        #expect(GalleryItem.souvenir(souvenir).id == GalleryItem.souvenir(souvenir).key)
    }

    @Test func urlsFallBackToTheOtherSize() {
        var shot = screenshot
        shot.thumbnailUrl = "thumb"
        shot.imageUrl = "full"
        #expect(GalleryItem.screenshot(shot).thumbnailUrl == "thumb")
        #expect(GalleryItem.screenshot(shot).fullUrl == "full")
        shot.thumbnailUrl = nil
        #expect(GalleryItem.screenshot(shot).thumbnailUrl == "full")
        shot.thumbnailUrl = "thumb"
        shot.imageUrl = nil
        #expect(GalleryItem.screenshot(shot).fullUrl == "thumb")
        #expect(GalleryItem.souvenir(souvenir).thumbnailUrl == souvenir.screenshotUrl)
        #expect(GalleryItem.souvenir(souvenir).fullUrl == souvenir.screenshotUrl)
    }

    @Test func capturedAtAndDescriptions() {
        #expect(GalleryItem.souvenir(souvenir).capturedAt == souvenir.capturedAt)
        #expect(GalleryItem.souvenir(souvenir).accessibilityDescription == "Screenshot for Chthonic Colleagues")
    }

    @Test func dotsWindowFiveAroundThePage() {
        #expect(GalleryViewerMath.dotRange(page: 0, count: 1).isEmpty)
        #expect(GalleryViewerMath.dotRange(page: 0, count: 3) == 0..<3)
        #expect(GalleryViewerMath.dotRange(page: 0, count: 10) == 0..<5)
        #expect(GalleryViewerMath.dotRange(page: 5, count: 10) == 3..<8)
        #expect(GalleryViewerMath.dotRange(page: 9, count: 10) == 5..<10)
    }

    @Test func loadsMoreThreeFromTheEnd() {
        #expect(!GalleryViewerMath.shouldLoadMore(page: 6, count: 10))
        #expect(GalleryViewerMath.shouldLoadMore(page: 7, count: 10))
        #expect(GalleryViewerMath.shouldLoadMore(page: 0, count: 2))
    }

    @Test func filmstripAndStartIndex() {
        #expect(GalleryViewerMath.filmstripLeadingIndex(selected: 0) == 0)
        #expect(GalleryViewerMath.filmstripLeadingIndex(selected: 5) == 3)
        #expect(GalleryViewerMath.clampedIndex(9, count: 3) == 2)
        #expect(GalleryViewerMath.clampedIndex(-1, count: 3) == 0)
        #expect(GalleryViewerMath.clampedIndex(0, count: 0) == 0)
    }

    @Test func adultSouvenirsWaitForConsentUnlessTheAlertIsOff() {
        let adult = GalleryItem.souvenir(SocialPreviews.souvenir(adultOnly: true))
        #expect(GalleryViewerMath.isMature(adult, warnMature: true, revealed: []))
        #expect(!GalleryViewerMath.isMature(adult, warnMature: false, revealed: []))
        #expect(!GalleryViewerMath.isMature(adult, warnMature: true, revealed: [adult.key]))
        #expect(!GalleryViewerMath.isMature(.souvenir(souvenir), warnMature: true, revealed: []))
        #expect(!GalleryViewerMath.isMature(.screenshot(screenshot), warnMature: true, revealed: []))
    }

    @Test func spoilersWaitForATap() {
        var shot = screenshot
        shot.isSpoiler = true
        let item = GalleryItem.screenshot(shot)
        #expect(GalleryViewerMath.isSpoiler(item, revealed: []))
        #expect(!GalleryViewerMath.isSpoiler(item, revealed: [item.key]))
        #expect(!GalleryViewerMath.isSpoiler(.souvenir(souvenir), revealed: []))
    }

    @Test func zoomLabelsUseTheLocalesSeparator() {
        #expect(GalleryViewerMath.zoomLabel(2.5, locale: Locale(identifier: "en_US")) == "2.5×")
        #expect(GalleryViewerMath.zoomLabel(2.5, locale: Locale(identifier: "pt_BR")) == "2,5×")
        #expect(GalleryViewerMath.zoomLabel(1.25, locale: Locale(identifier: "en_US")) == "1.3×")
    }

    @Test func zoomLabelsDefaultToTheDevicesLanguage() {
        #expect(GalleryViewerMath.zoomLabel(2.5) == GalleryViewerMath.zoomLabel(2.5, locale: DeviceLocale.current))
    }

    private func adult(_ id: String) -> GalleryItem {
        var souvenir = SocialPreviews.souvenir(adultOnly: true)
        souvenir.id = id
        return .souvenir(souvenir)
    }

    @Test func theMaturePromptWaitsForTheSettledPage() {
        let items: [GalleryItem] = [.souvenir(souvenir), adult("a1"), .screenshot(screenshot)]
        let pending = GalleryViewerMath.pendingMature(settledKey: "souvenir-a1", declinedKey: nil, items: items, warnMature: true, revealed: [])
        #expect(pending?.id == "a1")
        // Settled elsewhere (mid-jump), declined, revealed, or the alert turned off: no prompt.
        #expect(GalleryViewerMath.pendingMature(settledKey: items[0].key, declinedKey: nil, items: items, warnMature: true, revealed: []) == nil)
        #expect(GalleryViewerMath.pendingMature(settledKey: "souvenir-a1", declinedKey: "souvenir-a1", items: items, warnMature: true, revealed: []) == nil)
        #expect(GalleryViewerMath.pendingMature(settledKey: "souvenir-a1", declinedKey: nil, items: items, warnMature: true, revealed: ["souvenir-a1"]) == nil)
        #expect(GalleryViewerMath.pendingMature(settledKey: "souvenir-a1", declinedKey: nil, items: items, warnMature: false, revealed: []) == nil)
        #expect(GalleryViewerMath.pendingMature(settledKey: nil, declinedKey: nil, items: items, warnMature: true, revealed: []) == nil)
    }

    @Test func goBackReturnsToTheLastUncoveredPageOrCloses() {
        let items: [GalleryItem] = [.souvenir(souvenir), adult("a1")]
        #expect(GalleryViewerMath.goBackKey(lastUncoveredKey: items[0].key, items: items) == items[0].key)
        #expect(GalleryViewerMath.goBackKey(lastUncoveredKey: nil, items: items) == nil)
        // The page it came from has since left the gallery: close.
        #expect(GalleryViewerMath.goBackKey(lastUncoveredKey: "souvenir-gone", items: items) == nil)
    }

    @Test func blankDescriptionsAndTitlesAreLeftOut() {
        var described = souvenir
        #expect(GalleryViewerMath.description(described) == "Escape the Underworld for the first time.")
        described.achievementDescription = " \n\t "
        #expect(GalleryViewerMath.description(described) == nil)
        described.achievementDescription = nil
        #expect(GalleryViewerMath.description(described) == nil)
        #expect(GalleryViewerMath.description(nil) == nil)
        #expect(MatureCopy.souvenirMessage("  \n") == MatureCopy.souvenirMessage(nil))
        #expect(MatureCopy.souvenirMessage("Hades").hasPrefix("Hades may contain"))
    }

    @Test func infoLines() {
        var shot = screenshot
        shot.capturedAt = FakeData.now - 3 * FakeData.hour
        #expect(GalleryViewerMath.infoLine(.screenshot(shot), now: FakeData.now) == "Screenshot · 3 hours ago")
        #expect(GalleryViewerMath.infoLine(.souvenir(souvenir), now: FakeData.now).hasPrefix("Hades · "))
    }
}
