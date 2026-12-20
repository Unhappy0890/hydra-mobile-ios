import Foundation
import Testing
import HydraModel
import HydraData
@testable import HydraUI

@MainActor @Suite struct ReviewActionsTests {
    private let clock = ManualClock()

    /// Records what the actions asked for and showed.
    @MainActor final class Recorder {
        var votes: [(String, Vote)] = []
        var deletes: [String] = []
        var reports: [(String, ReviewReportReason, String)] = []
        var toasts: [String] = []
        var prompts: [String] = []
        var voteSucceeds = true
        var deleteSucceeds = true
        var reportResult = ReviewReportResult.sent
        var voteGate: CheckedContinuation<Void, Never>?
        var holdVotes = false
    }

    private func makeActions(_ recorder: Recorder, signedIn: Bool = true, canDelete: ((Review) -> Bool)? = nil) -> ReviewActions {
        let actions = ReviewActions(
            onVote: { review, vote in
                recorder.votes.append((review.id, vote))
                if recorder.holdVotes { await withCheckedContinuation { recorder.voteGate = $0 } }
                return recorder.voteSucceeds
            },
            onDelete: { review in
                recorder.deletes.append(review.id)
                return recorder.deleteSucceeds
            },
            onReport: { review, reason, description in
                recorder.reports.append((review.id, reason, description))
                return recorder.reportResult
            },
            canDelete: canDelete ?? { $0.isOwn },
            now: { [clock] in clock.now }
        )
        actions.signedIn = signedIn
        actions.toast = ToastAction { recorder.toasts.append($0.message) }
        actions.promptSignIn = { recorder.prompts.append($0) }
        return actions
    }

    private var someoneElses: Review { FakeData.reviews[0] }
    private var mine: Review {
        var review = FakeData.reviews[1]
        review.isOwn = true
        return review
    }

    @Test func guestsAreAskedToSignInToVote() async {
        let recorder = Recorder()
        let actions = makeActions(recorder, signedIn: false)
        actions.voteOn(someoneElses)(.up)
        await actions.settle()
        #expect(recorder.votes.isEmpty)
        #expect(recorder.prompts == ["Sign in to vote on reviews"])
    }

    @Test func aFailedVoteSaysSo() async {
        let recorder = Recorder()
        recorder.voteSucceeds = false
        let actions = makeActions(recorder)
        actions.voteOn(someoneElses)(.down)
        await actions.settle()
        #expect(recorder.votes.map(\.1) == [.down])
        #expect(recorder.toasts == ["Couldn't save your vote. Try again."])
    }

    @Test func oneVotePerReviewAtATime() async {
        let recorder = Recorder()
        recorder.holdVotes = true
        let actions = makeActions(recorder)
        actions.voteOn(someoneElses)(.up)
        await Task.yield()
        actions.voteOn(someoneElses)(.down)
        actions.voteOn(mine)(.up)
        while recorder.voteGate == nil { await Task.yield() }
        recorder.holdVotes = false
        recorder.voteGate?.resume()
        await actions.settle()
        #expect(recorder.votes.map(\.0) == [someoneElses.id, mine.id] || recorder.votes.map(\.0) == [someoneElses.id])
        #expect(!recorder.votes.contains { $0.0 == someoneElses.id && $0.1 == .down })
        // Once it lands, the review takes votes again.
        clock.elapsed += .milliseconds(500)
        actions.voteOn(someoneElses)(.down)
        await actions.settle()
        #expect(recorder.votes.contains { $0.0 == someoneElses.id && $0.1 == .down })
    }

    @Test func onlyYourOwnReviewsDelete() async {
        let recorder = Recorder()
        let actions = makeActions(recorder)
        #expect(actions.deleteOf(someoneElses) == nil)
        actions.deleteOf(mine)?()
        await actions.settle()
        #expect(recorder.deletes == [mine.id])
        #expect(recorder.toasts == ["Review deleted"])
        recorder.deleteSucceeds = false
        actions.deleteOf(mine)?()
        await actions.settle()
        #expect(recorder.toasts.last == "Couldn't delete your review. Try again.")
    }

    @Test func screensCanWidenWhoDeletes() {
        let actions = makeActions(Recorder(), canDelete: { _ in true })
        #expect(actions.deleteOf(someoneElses) != nil)
        #expect(actions.reportOf(someoneElses) == nil, "what you can delete you don't report")
    }

    @Test func reportsAreForOthersReviewsWhenSignedIn() {
        let recorder = Recorder()
        #expect(makeActions(recorder).reportOf(someoneElses) != nil)
        #expect(makeActions(recorder).reportOf(mine) == nil)
        #expect(makeActions(recorder, signedIn: false).reportOf(someoneElses) == nil)
    }

    @Test func reportingOpensTheSheetThenSendsAndSaysTheResult() async {
        let recorder = Recorder()
        recorder.reportResult = .alreadyReported
        let actions = makeActions(recorder)
        actions.reportOf(someoneElses)?()
        #expect(actions.reporting?.id == someoneElses.id)
        actions.submitReport(reason: .spam, description: "Ads")
        #expect(actions.reporting == nil)
        await actions.settle()
        #expect(recorder.reports.map(\.1) == [.spam])
        #expect(recorder.reports.map(\.2) == ["Ads"])
        #expect(recorder.toasts == ["You already reported this"])
    }

    @Test func dismissingTheSheetSendsNothing() async {
        let recorder = Recorder()
        let actions = makeActions(recorder)
        actions.reportOf(someoneElses)?()
        actions.dismissReport()
        actions.submitReport(reason: .spam, description: "")
        await actions.settle()
        #expect(recorder.reports.isEmpty)
    }
}

@Suite struct ReviewReportCopyTests {
    @Test func resultMessages() {
        #expect(ReviewReportResult.allCases.map(\.message) == [
            "Report sent. Thanks, moderators will review it.",
            "You already reported this",
            "You've sent too many reports. Try again later.",
            "This is no longer available",
            "Couldn't send the report. Try again.",
        ])
    }

    @Test func reasonLabels() {
        #expect(ReviewReportReason.allCases.map(reviewReportReasonLabel) == [
            "Hate speech", "Sexual content", "Violence", "Spam", "Personal information", "Other",
        ])
    }

    @Test func descriptionsStopAt255() {
        #expect(clampedReportDescription(String(repeating: "a", count: 300)).count == 255)
        #expect(clampedReportDescription("short") == "short")
    }

    @Test func descriptionsCountUTF16UnitsAsAndroidAndTheAPIDo() {
        // "👍" is two UTF-16 units: Android's `String.length` counts it twice.
        #expect(reportDescriptionLength("👍👍") == 4)
        #expect(reportDescriptionLength("Olá") == 3)
        // 128 thumbs are 256 units: one too many, and the cut doesn't leave half an emoji.
        let thumbs = String(repeating: "👍", count: 128)
        let clamped = clampedReportDescription(thumbs)
        #expect(clamped == String(repeating: "👍", count: 127))
        #expect(reportDescriptionLength(clamped) == 254)
        let mixed = String(repeating: "a", count: 254) + "👍b"
        #expect(clampedReportDescription(mixed) == String(repeating: "a", count: 254))
        #expect(reportDescriptionLength(clampedReportDescription(String(repeating: "é", count: 300))) == 255)
    }

    @Test func socialLabels() {
        #expect(reviewRepliesLabel(0) == "Reply")
        #expect(reviewRepliesLabel(1) == "1 reply")
        #expect(reviewRepliesLabel(4) == "4 replies")
        let utc = TimeZone(identifier: "UTC")!
        #expect(formatReviewDate(FakeData.now, locale: Locale(identifier: "en_US"), timeZone: utc) == "Dec 15, 2025")
        // Android's `DateFormat` follows the device's language, not the app's English.
        #expect(formatReviewDate(FakeData.now, timeZone: utc) == formatReviewDate(FakeData.now, locale: DeviceLocale.current, timeZone: utc))
        #expect(formatReviewDate(FakeData.now, locale: Locale(identifier: "pt_BR"), timeZone: utc).contains("2025"))
        #expect(formatReviewDate(FakeData.now, locale: Locale(identifier: "pt_BR"), timeZone: utc) != "Dec 15, 2025")
    }
}
