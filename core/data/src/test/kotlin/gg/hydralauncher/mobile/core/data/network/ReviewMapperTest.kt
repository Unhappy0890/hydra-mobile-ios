package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.model.VoteTally
import gg.hydralauncher.mobile.core.network.model.GameReviewDto
import gg.hydralauncher.mobile.core.network.model.ReviewAnswerDto
import gg.hydralauncher.mobile.core.network.model.ReviewUserDto
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ReviewMapperTest {

    private val translations = mapOf("en" to "<p>Great game.</p>", "de" to "<p>Tolles Spiel.</p>")

    private val review = GameReviewDto(
        id = "pn86jlav",
        reviewHtml = "<p>Ótimo jogo.</p>",
        score = 5,
        createdAt = "2025-10-20T10:34:14.598Z",
        user = ReviewUserDto(id = "user0001", displayName = "Player 0001"),
        translations = translations,
        detectedLanguage = "pt",
        hasDownvoted = true,
    )

    @Test
    fun translationIsPickedForAnotherBaseLanguage() {
        assertEquals("<p>Great game.</p>", translationFor(translations, "pt", "en"))
        // Regional variants read the same language, like desktop's getBaseLanguage.
        assertEquals("<p>Great game.</p>", translationFor(translations, "pt-BR", "en-US"))
        assertNull(translationFor(translations + ("pt" to "x"), "pt", "pt-BR"))
    }

    @Test
    fun noTranslationWithoutADetectedLanguageOrAMatchingOne() {
        assertNull(translationFor(translations, null, "en"))
        assertNull(translationFor(translations, "", "en"))
        assertNull(translationFor(translations, "pt", "ja"))
    }

    @Test
    fun translatedReviewKeepsItsOriginal() {
        val model = review.toModel(fallbackGame = null, language = "en")

        assertEquals("<p>Great game.</p>", model.content)
        assertEquals("<p>Ótimo jogo.</p>", model.originalContent)
        assertEquals("pt", model.originalLanguage)
        assertTrue(model.isTranslated)
        assertEquals(Vote.Down, model.myVote)
        assertFalse(model.isOwn)
    }

    @Test
    fun yourOwnReviewReadsAsYouWroteIt() {
        val model = review.toModel(fallbackGame = null, meId = "user0001", language = "en")

        assertEquals("<p>Ótimo jogo.</p>", model.content)
        assertNull(model.originalLanguage)
        assertTrue(model.isOwn)
    }

    @Test
    fun repliesTranslateLikeReviews() {
        val reply = ReviewAnswerDto(
            id = "6RQ7ZEgD",
            answerHtml = "<p>Concordo.</p>",
            createdAt = "2026-06-28T01:27:34.914Z",
            user = ReviewUserDto(id = "user0003", displayName = "Player 0003"),
            translations = mapOf("en" to "<p>Agreed.</p>"),
            detectedLanguage = "pt",
            hasUpvoted = true,
        ).toModel(language = "en")

        assertEquals("<p>Agreed.</p>", reply.content)
        assertEquals("<p>Concordo.</p>", reply.originalContent)
        assertEquals("pt", reply.originalLanguage)
        assertEquals(Vote.Up, reply.myVote)
    }

    @Test
    fun votesToggleAndSwitchLikeTheApi() {
        val none = VoteTally(upvotes = 3, downvotes = 1, myVote = null)

        val up = none.toggle(Vote.Up)
        assertEquals(VoteTally(4, 1, Vote.Up), up)
        // The same vote again takes it back.
        assertEquals(none, up.toggle(Vote.Up))
        // The other vote switches it.
        assertEquals(VoteTally(3, 2, Vote.Down), up.toggle(Vote.Down))
        // Counts never go below zero, even when the server's were stale.
        assertEquals(VoteTally(0, 0, null), VoteTally(0, 0, Vote.Up).toggle(Vote.Up))
    }
}
