import HydraModel
import HydraNetwork
import Testing

@testable import HydraData

@Suite struct ReviewMapperTests {
    private let translations = ["en": "<p>Great game.</p>", "de": "<p>Tolles Spiel.</p>"]

    private func review() -> GameReviewDTO {
        GameReviewDTO(
            id: "pn86jlav",
            reviewHtml: "<p>Ótimo jogo.</p>",
            score: 5,
            createdAt: "2025-10-20T10:34:14.598Z",
            user: ReviewUserDTO(id: "user0001", displayName: "Player 0001"),
            translations: translations,
            detectedLanguage: "pt",
            hasDownvoted: true
        )
    }

    @Test func translationIsPickedForAnotherBaseLanguage() {
        #expect(translationFor(translations, detectedLanguage: "pt", language: "en") == "<p>Great game.</p>")
        // Regional variants read the same language, like desktop's getBaseLanguage.
        #expect(translationFor(translations, detectedLanguage: "pt-BR", language: "en-US") == "<p>Great game.</p>")
        #expect(translationFor(translations.merging(["pt": "x"]) { $1 }, detectedLanguage: "pt", language: "pt-BR") == nil)
    }

    @Test func noTranslationWithoutADetectedLanguageOrAMatchingOne() {
        #expect(translationFor(translations, detectedLanguage: nil, language: "en") == nil)
        #expect(translationFor(translations, detectedLanguage: "", language: "en") == nil)
        #expect(translationFor(translations, detectedLanguage: "pt", language: "ja") == nil)
    }

    @Test func translatedReviewKeepsItsOriginal() {
        let model = review().toModel(fallbackGame: nil, language: "en")

        #expect(model.content == "<p>Great game.</p>")
        #expect(model.originalContent == "<p>Ótimo jogo.</p>")
        #expect(model.originalLanguage == "pt")
        #expect(model.isTranslated)
        #expect(model.myVote == .down)
        #expect(!model.isOwn)
    }

    @Test func yourOwnReviewReadsAsYouWroteIt() {
        let model = review().toModel(fallbackGame: nil, meId: "user0001", language: "en")

        #expect(model.content == "<p>Ótimo jogo.</p>")
        #expect(model.originalLanguage == nil)
        #expect(model.isOwn)
    }

    @Test func repliesTranslateLikeReviews() {
        let reply = ReviewAnswerDTO(
            id: "6RQ7ZEgD",
            answerHtml: "<p>Concordo.</p>",
            createdAt: "2026-06-28T01:27:34.914Z",
            user: ReviewUserDTO(id: "user0003", displayName: "Player 0003"),
            translations: ["en": "<p>Agreed.</p>"],
            detectedLanguage: "pt",
            hasUpvoted: true
        ).toModel(language: "en")

        #expect(reply.content == "<p>Agreed.</p>")
        #expect(reply.originalContent == "<p>Concordo.</p>")
        #expect(reply.originalLanguage == "pt")
        #expect(reply.myVote == .up)
    }

    @Test func votesToggleAndSwitchLikeTheApi() {
        let none = VoteTally(upvotes: 3, downvotes: 1, myVote: nil)

        let up = none.toggle(vote: .up)
        #expect(up == VoteTally(upvotes: 4, downvotes: 1, myVote: .up))
        // The same vote again takes it back.
        #expect(up.toggle(vote: .up) == none)
        // The other vote switches it.
        #expect(up.toggle(vote: .down) == VoteTally(upvotes: 3, downvotes: 2, myVote: .down))
        // Counts never go below zero, even when the server's were stale.
        #expect(VoteTally(upvotes: 0, downvotes: 0, myVote: .up).toggle(vote: .up) == VoteTally(upvotes: 0, downvotes: 0, myVote: nil))
    }

    @Test func missingFieldsTakeKotlinsDefaults() throws {
        let model = try dto(GameReviewDTO.self, """
            {"id":"r1","score":9,"createdAt":"2025-10-20T10:34:14.598Z","user":{"id":"u","displayName":"U","backgroundImageUrl":"x"},
             "reviewHtml":null,"upvotes":null}
            """).toModel(fallbackGame: GameSummary(id: "steam:1", title: "G", coverUrl: "c"), language: "en")

        #expect(model.score == 5)  // coerced into 1...5
        #expect(model.content == "")
        #expect(model.upvotes == 0)
        #expect(model.playtimeMinutes == 0)
        #expect(model.game.id == "steam:1")
        #expect(model.author.isCloudSubscriber)
        #expect(model.createdAt == 1_760_956_454_598)
    }

    @Test func reviewGameFallsBackToAnIconCover() throws {
        let model = try dto(GameReviewDTO.self, """
            {"id":"r1","score":0,"createdAt":"bad","user":{"id":"u","displayName":"U"},
             "game":{"objectId":"7","shop":"epic","title":"T","iconUrl":"https://i/icon.png"},
             "recompilation":{"slug":"s","name":"  "}}
            """).toModel(fallbackGame: nil, language: "en")

        #expect(model.game == GameSummary(id: "epic:7", title: "T", coverUrl: "https://i/icon.png"))
        #expect(model.score == 1)
        #expect(model.createdAt == 0)
        #expect(model.recompilationName == nil)
    }

    @Test func reviewHtmlEscapesAndSplitsLines() {
        #expect(reviewHtml("  Good <b>& fun\r\nSecond  ") == "<p>Good &lt;b&gt;&amp; fun</p><p>Second</p>")
        #expect(reviewHtml("") == "<p></p>")
    }

    @Test func apiValues() {
        #expect(Vote.up.apiValue == "upvote")
        #expect(Vote.down.apiValue == "downvote")
        #expect(voteOf(hasUpvoted: true, hasDownvoted: true) == .up)
        #expect(voteOf(hasUpvoted: false, hasDownvoted: false) == nil)
    }
}
