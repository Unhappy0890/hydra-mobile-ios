import Testing
import HydraData
import HydraModel
@testable import GameFeature

@MainActor
@Suite struct ReviewComposerTests {
    @Test func opensAtTheTappedScore() {
        let composer = ReviewComposer()
        composer.open(score: 4)
        #expect(composer.draft.isOpen)
        #expect(composer.draft.score == 4)
        composer.dismiss()
        #expect(!composer.draft.isOpen)
        #expect(composer.draft.score == 4)
    }

    @Test func canSubmitNeedsAScoreAndText() {
        #expect(!ReviewDraft(score: 0, text: "Great").canSubmit)
        #expect(!ReviewDraft(score: 3, text: "   \n").canSubmit)
        #expect(!ReviewDraft(score: 6, text: "Great").canSubmit)
        #expect(!ReviewDraft(score: 3, text: "Great", isSubmitting: true).canSubmit)
        #expect(ReviewDraft(score: 3, text: "Great").canSubmit)
    }

    @Test func textIsCappedAtTheReviewLength() {
        let composer = ReviewComposer()
        composer.setText(String(repeating: "a", count: 1_200))
        #expect(composer.draft.text.count == ReviewComposer.maxReviewLength)
    }

    @Test func capKeepsWholeCharacters() {
        // 999 units, then a two-unit emoji that would cross the limit.
        let text = String(repeating: "a", count: 999) + "😀"
        let clamped = ReviewComposer.clamped(text)
        #expect(clamped == String(repeating: "a", count: 999))
        #expect(ReviewComposer.length(of: "😀") == 2)
    }

    @Test func postsTheTrimmedDraftAndClearsIt() async {
        let composer = ReviewComposer()
        composer.open(score: 5)
        composer.setText("  Loved it  ")
        var sent: (Int, String)?
        let posted = await composer.submit { score, text in
            sent = (score, text)
            return true
        }
        #expect(posted == true)
        #expect(sent?.0 == 5)
        #expect(sent?.1 == "Loved it")
        #expect(composer.draft == ReviewDraft())
    }

    @Test func keepsTheDraftWhenPostingFails() async {
        let composer = ReviewComposer()
        composer.open(score: 2)
        composer.setText("Meh")
        let posted = await composer.submit { _, _ in false }
        #expect(posted == false)
        #expect(composer.draft.isOpen)
        #expect(composer.draft.text == "Meh")
        #expect(!composer.draft.isSubmitting)
    }

    @Test func doesNotSendAnIncompleteDraft() async {
        let composer = ReviewComposer()
        composer.open()
        composer.setText("No score")
        var called = false
        let posted = await composer.submit { _, _ in
            called = true
            return true
        }
        #expect(posted == nil)
        #expect(!called)
    }

    @Test func clearsSubmittingWhenPostingThrows() async {
        struct Boom: Error {}
        let composer = ReviewComposer()
        composer.open(score: 3)
        composer.setText("Fine")
        await #expect(throws: Boom.self) {
            _ = try await composer.submit { _, _ in throw Boom() }
        }
        #expect(!composer.draft.isSubmitting)
        #expect(composer.draft.text == "Fine")
    }
}

@Suite struct ReviewGateTests {
    private func details(playtime: Int, inLibrary: Bool = true, ownReview: Bool = false) -> GameDetails {
        var details = FakeData.details(for: FakeData.witcher)
        details.playtimeMinutes = playtime
        details.inLibrary = inLibrary
        if ownReview { details.reviews[0].isOwn = true }
        return details
    }

    @Test func guestsMayRateButAreNeverLockedOrPrompted() {
        let gate = reviewGateOf(details: details(playtime: 0), signedIn: false, hasReviewed: nil, promptDismissedAt: 0, now: FakeData.now)
        #expect(gate == ReviewGate(canRate: true, locked: false, showPrompt: false))
    }

    @Test func lockedUntilAnHourOfPlay() {
        let gate = reviewGateOf(details: details(playtime: 59), signedIn: true, hasReviewed: false, promptDismissedAt: 0, now: FakeData.now)
        #expect(gate == ReviewGate(canRate: false, locked: true, showPrompt: false))
        #expect(hasReviewPlaytime(60))
        #expect(!hasReviewPlaytime(59))
    }

    @Test func promptsPlayersInTheirLibraryWhoHaveNotReviewed() {
        let gate = reviewGateOf(details: details(playtime: 120), signedIn: true, hasReviewed: false, promptDismissedAt: 0, now: FakeData.now)
        #expect(gate == ReviewGate(canRate: true, locked: false, showPrompt: true))
    }

    @Test func promptStaysQuietForAWeekAfterMaybeLater() {
        let week = ReviewRules.promptQuietMillis
        let quiet = reviewGateOf(details: details(playtime: 120), signedIn: true, hasReviewed: false, promptDismissedAt: FakeData.now - week + 1, now: FakeData.now)
        #expect(!quiet.showPrompt)
        let back = reviewGateOf(details: details(playtime: 120), signedIn: true, hasReviewed: false, promptDismissedAt: FakeData.now - week, now: FakeData.now)
        #expect(back.showPrompt)
    }

    @Test func noPromptUntilTheReviewCheckAnswers() {
        let gate = reviewGateOf(details: details(playtime: 120), signedIn: true, hasReviewed: nil, promptDismissedAt: 0, now: FakeData.now)
        #expect(!gate.showPrompt)
        #expect(gate.canRate)
    }

    @Test func reviewedGamesCannotBeRatedAgain() {
        let byCheck = reviewGateOf(details: details(playtime: 120), signedIn: true, hasReviewed: true, promptDismissedAt: 0, now: FakeData.now)
        #expect(byCheck == ReviewGate(canRate: false, locked: false, showPrompt: false))
        let byList = reviewGateOf(details: details(playtime: 10, ownReview: true), signedIn: true, hasReviewed: nil, promptDismissedAt: 0, now: FakeData.now)
        #expect(byList == ReviewGate(canRate: false, locked: false, showPrompt: false))
    }

    @Test func noPromptOutsideTheLibrary() {
        let gate = reviewGateOf(details: details(playtime: 120, inLibrary: false), signedIn: true, hasReviewed: false, promptDismissedAt: 0, now: FakeData.now)
        #expect(!gate.showPrompt)
    }

    @Test func labelsAndPlurals() {
        #expect(scoreLabel(1) == "Very negative")
        #expect(scoreLabel(3) == "Neutral")
        #expect(scoreLabel(5) == "Very positive")
        #expect(reviewsCount(1) == "1 review")
        #expect(reviewsCount(0) == "0 reviews")
        #expect(rateStars(1) == "Rate 1 star")
        #expect(rateStars(4) == "Rate 4 stars")
        #expect(scoreStars(2) == "2 stars")
    }
}
