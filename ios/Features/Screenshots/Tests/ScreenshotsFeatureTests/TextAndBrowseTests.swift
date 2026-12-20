import Foundation
import Testing
import HydraData
import HydraModel
@testable import ScreenshotsFeature

@Suite struct CommentTextTests {
    @Test func htmlWrapsEachLineAndEscapes() {
        #expect(commentHtml("  hello & <b>bye</b>\nsecond  ") == "<p>hello &amp; &lt;b&gt;bye&lt;/b&gt;</p><p>second</p>")
    }

    @Test func textReversesHtml() {
        #expect(commentText("<p>a &amp; b</p><p>c &lt;d&gt;</p>") == "a & b\nc <d>")
        #expect(commentText("one<br/>two<BR>three") == "one\ntwo\nthree")
        #expect(commentText("<p>it&#39;s &quot;fine&quot;&nbsp;ok</p>") == "it's \"fine\" ok")
    }

    @Test func roundTrips() {
        let text = "Line one & two\nLine <three>"
        #expect(commentText(commentHtml(text)) == text)
    }

    @Test func windowsLineEndingsMakeOneParagraphEach() {
        #expect(commentHtml("a\r\nb") == "<p>a</p><p>b</p>")
    }

    @Test func kotlinLengthAndPrefixCountUtf16WithoutSplittingCharacters() {
        #expect("abc".kotlinLength == 3)
        #expect("😀".kotlinLength == 2)
        #expect("abc".kotlinPrefix(5) == "abc")
        #expect("ab😀c".kotlinPrefix(3) == "ab")
        #expect("ab😀c".kotlinPrefix(4) == "ab😀")
        #expect("👍🏽x".kotlinPrefix(3) == "")
        #expect("".kotlinPrefix(0) == "")
    }

    @Test func draftCanSubmit() {
        #expect(!CommentDraft().canSubmit)
        #expect(!CommentDraft(text: "   \n").canSubmit)
        #expect(CommentDraft(text: "hi").canSubmit)
        #expect(!CommentDraft(text: "hi", submitting: true).canSubmit)
        #expect(!CommentDraft(text: String(repeating: "a", count: commentMaxLength + 1)).canSubmit)
    }
}

@Suite struct CaptureDayTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func shot(_ id: String, at date: Date) -> Screenshot {
        var shot = FakeData.screenshot(id, owner: FakeData.me)
        shot.capturedAt = Int64(date.timeIntervalSince1970 * 1000)
        return shot
    }

    @Test func groupsNewestFirstByDay() {
        let noon = Date(timeIntervalSince1970: 1_765_800_000)
        let groups = CaptureDays.group([
            shot("old", at: noon.addingTimeInterval(-3 * 86_400)),
            shot("a", at: noon),
            shot("b", at: noon.addingTimeInterval(60)),
        ], calendar: calendar)
        #expect(groups.map { $0.screenshots.map(\.id) } == [["b", "a"], ["old"]])
    }

    @Test func labelsTodayYesterdayAndDates() {
        let now = Date(timeIntervalSince1970: 1_765_800_000)
        let locale = Locale(identifier: "en_US")
        #expect(CaptureDays.label(for: calendar.startOfDay(for: now), now: now, calendar: calendar, locale: locale) == "Today")
        #expect(CaptureDays.label(for: calendar.startOfDay(for: now.addingTimeInterval(-86_400)), now: now, calendar: calendar, locale: locale) == "Yesterday")
        let sameYear = calendar.startOfDay(for: now.addingTimeInterval(-10 * 86_400))
        #expect(CaptureDays.label(for: sameYear, now: now, calendar: calendar, locale: locale) == "Friday, December 5")
        let otherYear = calendar.startOfDay(for: now.addingTimeInterval(-400 * 86_400))
        #expect(CaptureDays.label(for: otherYear, now: now, calendar: calendar, locale: locale).hasSuffix("2024"))
    }
}

@MainActor @Suite struct SettingsEditTests {
    private var shot: Screenshot {
        var shot = FakeData.screenshot("s", owner: FakeData.me, isMine: true)
        shot.description = "Sunset"
        shot.visibility = .friendsOnly
        return shot
    }

    private func edit(_ shot: Screenshot, description: String? = nil, visibility: ProfileVisibility? = nil, spoiler: Bool? = nil, comments: Bool? = nil, feature: Bool = true, title: String = "") -> ScreenshotEdit {
        ScreenshotSettingsSheet.edit(
            for: shot, description: description ?? shot.description ?? "", gameTitle: title.isEmpty ? shot.game.title ?? "" : title,
            visibility: visibility ?? shot.visibility ?? .public, spoiler: spoiler ?? shot.isSpoiler,
            comments: comments ?? shot.commentsEnabled, commentsFeature: feature
        )
    }

    @Test func unchangedIsEmpty() { #expect(edit(shot) == ScreenshotEdit()) }

    @Test func onlyWhatChangedIsSent() {
        #expect(edit(shot, description: "  New  ") == ScreenshotEdit(description: "New"))
        #expect(edit(shot, visibility: .private) == ScreenshotEdit(visibility: .private))
        #expect(edit(shot, spoiler: true) == ScreenshotEdit(isSpoiler: true))
        #expect(edit(shot, comments: false) == ScreenshotEdit(commentsEnabled: false))
    }

    @Test func commentsIgnoredWhenFeatureIsOff() {
        #expect(edit(shot, comments: false, feature: false) == ScreenshotEdit())
    }

    @Test func gameTitleOnlyForCustomGames() {
        #expect(edit(shot, title: "Mine") == ScreenshotEdit())
        var custom = shot
        custom.game = ScreenshotGame(shop: "custom", objectId: nil, title: "Old", iconUrl: nil, isCustom: true)
        #expect(edit(custom, title: " New ") == ScreenshotEdit(customGameTitle: "New"))
    }

    @Test func reportReasonsForComments() {
        #expect(ScreenshotReportSheet.reasons(forComment: true).count == ScreenshotReportReason.allCases.count - 1)
        #expect(!ScreenshotReportSheet.reasons(forComment: true).contains(.notGameScreenshot))
    }

    @Test func exportDetectsImageTypes() {
        #expect(ScreenshotExport.fileExtension(of: Data([0x89, 0x50, 0x4E, 0x47, 0, 0])) == "png")
        #expect(ScreenshotExport.fileExtension(of: Data("RIFF....WEBPVP8 ".utf8)) == "webp")
        #expect(ScreenshotExport.fileExtension(of: Data([0xFF, 0xD8, 0xFF, 0xE0])) == "jpg")
    }
}

@Suite struct BrowseSwipeTests {
    @Test func beginsOnlySidewaysTowardsANeighbour() {
        #expect(BrowseSwipeRule.begins(vx: -300, vy: 20, hasPrevious: false, hasNext: true))
        #expect(!BrowseSwipeRule.begins(vx: -300, vy: 20, hasPrevious: true, hasNext: false))
        #expect(BrowseSwipeRule.begins(vx: 300, vy: 20, hasPrevious: true, hasNext: false))
        #expect(!BrowseSwipeRule.begins(vx: 300, vy: 20, hasPrevious: false, hasNext: true))
        #expect(!BrowseSwipeRule.begins(vx: 20, vy: 300, hasPrevious: true, hasNext: true))
        #expect(!BrowseSwipeRule.begins(vx: 0, vy: 0, hasPrevious: true, hasNext: true))
    }

    @Test func stepsPastAndroidsSixtyFourPoints() {
        #expect(BrowseSwipeRule.step(dx: -65) == 1)
        #expect(BrowseSwipeRule.step(dx: 65) == -1)
        #expect(BrowseSwipeRule.step(dx: 64) == nil)
        #expect(BrowseSwipeRule.step(dx: -20) == nil)
    }
}
