import Testing
@testable import HydraModel

struct AchievementTests {
    private func make(rarity: Double? = nil, unlockedAt: Int64? = nil, withoutDate: Bool = false) -> Achievement {
        Achievement(
            id: "a", name: "n", description: nil, iconUrl: "i", lockedIconUrl: nil, points: nil,
            rarityPercent: rarity, unlockedAt: unlockedAt, unlockedWithoutDate: withoutDate
        )
    }

    @Test func rareBelowTenPercentOnly() {
        #expect(make(rarity: 9.99).isRare)
        #expect(!make(rarity: 10.0).isRare)
        #expect(!make(rarity: 50).isRare)
        #expect(!make(rarity: nil).isRare)
    }

    @Test func unlockedWithADateOrWithout() {
        #expect(!make().isUnlocked)
        #expect(make(unlockedAt: 1).isUnlocked)
        #expect(make(withoutDate: true).isUnlocked)
    }
}

struct VoteTallyTests {
    @Test func firstVoteCounts() {
        let tally = VoteTally(upvotes: 2, downvotes: 1, myVote: nil)
        #expect(tally.toggle(vote: .up) == VoteTally(upvotes: 3, downvotes: 1, myVote: .up))
        #expect(tally.toggle(vote: .down) == VoteTally(upvotes: 2, downvotes: 2, myVote: .down))
    }

    @Test func sameVoteAgainTakesItBack() {
        let tally = VoteTally(upvotes: 3, downvotes: 1, myVote: .up)
        #expect(tally.toggle(vote: .up) == VoteTally(upvotes: 2, downvotes: 1, myVote: nil))
    }

    @Test func otherVoteSwitches() {
        let tally = VoteTally(upvotes: 3, downvotes: 1, myVote: .up)
        #expect(tally.toggle(vote: .down) == VoteTally(upvotes: 2, downvotes: 2, myVote: .down))
    }

    @Test func neverGoesBelowZero() {
        // Stale counts: the API said 0 upvotes but we hold an up vote.
        let tally = VoteTally(upvotes: 0, downvotes: 0, myVote: .up)
        #expect(tally.toggle(vote: .up) == VoteTally(upvotes: 0, downvotes: 0, myVote: nil))
        #expect(tally.toggle(vote: .down) == VoteTally(upvotes: 0, downvotes: 1, myVote: .down))
    }
}

struct ReviewTests {
    @Test func originalContentDefaultsToContent() {
        #expect(makeReview(content: "hello").originalContent == "hello")
    }

    @Test func translationIsKnownByTheOriginalLanguage() {
        var review = makeReview()
        #expect(!review.isTranslated)
        review.originalLanguage = "pt"
        #expect(review.isTranslated)
    }

    @Test func tallyReflectsTheCounts() {
        #expect(makeReview(upvotes: 4, downvotes: 2, myVote: .down).tally == VoteTally(upvotes: 4, downvotes: 2, myVote: .down))
    }

    @Test func withTallyReplacesOnlyTheVoteFields() {
        let review = makeReview(content: "x")
        let updated = review.withTally(tally: VoteTally(upvotes: 9, downvotes: 8, myVote: .up))
        #expect(updated.upvotes == 9)
        #expect(updated.downvotes == 8)
        #expect(updated.myVote == .up)
        #expect(updated.content == "x")
        #expect(updated.id == review.id)
    }

    @Test func replyDefaultsAndWithTally() {
        let reply = ReviewReply(id: "p", author: makeUser(), createdAt: 0, content: "c", upvotes: 1, downvotes: 0)
        #expect(reply.originalContent == "c")
        let updated = reply.withTally(tally: VoteTally(upvotes: 0, downvotes: 3, myVote: .down))
        #expect(updated.tally == VoteTally(upvotes: 0, downvotes: 3, myVote: .down))
        #expect(reply.tally == VoteTally(upvotes: 1, downvotes: 0, myVote: nil))
    }

    @Test func sortApiValuesAndLabels() {
        #expect(ReviewSort.allCases.map(\.apiValue) == ["most_voted", "newest", "oldest", "score_high", "score_low"])
        #expect(ReviewSort.allCases.map(\.label) == ["Most voted", "Newest", "Oldest", "Highest score", "Lowest score"])
    }
}

struct GameDetailsTests {
    @Test func defaults() {
        let details = GameDetails(
            game: makeGame(), inLibrary: false, isFavorite: false, media: [], stats: nil, howLongToBeat: [],
            achievements: [], achievementsTotal: 0, reviewSummary: ReviewSummary(average: nil, count: 0), reviews: []
        )
        #expect(details.similar.isEmpty)
        #expect(details.playtimeMinutes == 0)
        #expect(!details.manualPlaytime)
        #expect(details.regions.isEmpty)
        #expect(details.reviewSummary.distribution.isEmpty)
    }
}
