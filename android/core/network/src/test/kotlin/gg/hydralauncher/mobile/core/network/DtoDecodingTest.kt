package gg.hydralauncher.mobile.core.network

import gg.hydralauncher.mobile.core.network.model.AchievementDto
import gg.hydralauncher.mobile.core.network.model.CatalogueSearchResponseDto
import gg.hydralauncher.mobile.core.network.model.GameStatsDto
import gg.hydralauncher.mobile.core.network.model.ReviewAnswersResponseDto
import gg.hydralauncher.mobile.core.network.model.ReviewsResponseDto
import gg.hydralauncher.mobile.core.network.model.ShopAssetsDto
import gg.hydralauncher.mobile.core.network.model.SteamAppDetailsEnvelopeDto
import gg.hydralauncher.mobile.core.network.model.UserFriendsDto
import gg.hydralauncher.mobile.core.network.model.UserLibraryDto
import gg.hydralauncher.mobile.core.network.model.UserProfileDto
import gg.hydralauncher.mobile.core.network.model.UserReviewsResponseDto
import gg.hydralauncher.mobile.core.network.model.UserStatsDto
import kotlinx.serialization.decodeFromString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Decodes anonymised responses captured from the production API. */
class DtoDecodingTest {

    private fun fixture(name: String): String =
        requireNotNull(javaClass.classLoader?.getResource("$name.json")) { "missing $name.json" }.readText()

    @Test
    fun gameStatsWithAndWithoutTheScoreBreakdown() {
        val stats = HydraJson.decodeFromString<GameStatsDto>(
            """{"playerCount":331,"downloadCount":660263,"averageScore":4.9,"reviewCount":756,
                "scoreDistribution":{"1":6,"2":1,"3":6,"4":27,"5":716}}""",
        )
        assertEquals(4.9, stats.averageScore!!, 0.0)
        assertEquals(mapOf(1 to 6, 2 to 1, 3 to 6, 4 to 27, 5 to 716), stats.scoreDistribution)

        // Stats the API cached before it sent the breakdown.
        val cached = HydraJson.decodeFromString<GameStatsDto>(
            """{"playerCount":210,"downloadCount":334752,"averageScore":5,"reviewCount":660}""",
        )
        assertTrue(cached.scoreDistribution.isEmpty())
    }

    @Test
    fun reviews() {
        val dto = HydraJson.decodeFromString<ReviewsResponseDto>(fixture("reviews"))
        assertTrue(dto.totalCount > 0)
        assertTrue(dto.reviews.all { it.score in 1..5 && it.user.displayName.isNotBlank() })
    }

    @Test
    fun reviewAnswers() {
        // Shaped after the API's formatReviewAnswer, with the ids and names of reviews.json.
        val dto = HydraJson.decodeFromString<ReviewAnswersResponseDto>(fixture("answers"))
        assertEquals(3, dto.totalCount)
        assertEquals("pt", dto.answers.first().detectedLanguage)
        assertTrue(dto.answers.first().hasUpvoted)
        assertEquals("", dto.answers[1].detectedLanguage)
        assertTrue(dto.answers.last().isBlocked)
    }

    @Test
    fun catalogueSearch() {
        val dto = HydraJson.decodeFromString<CatalogueSearchResponseDto>(fixture("search"))
        assertTrue(dto.count > 0)
        assertEquals("Hollow Knight", dto.edges.first().title)
    }

    @Test
    fun similarGames() {
        val dto = HydraJson.decodeFromString<List<ShopAssetsDto>>(fixture("similar"))
        assertTrue(dto.isNotEmpty() && dto.all { it.shop == "steam" })
    }

    @Test
    fun achievements() {
        val dto = HydraJson.decodeFromString<List<AchievementDto>>(fixture("ach"))
        assertEquals(52, dto.size)
        assertEquals("Equipped", dto.first().displayName)
    }

    @Test
    fun userProfileStatsLibraryReviewsFriends() {
        val profile = HydraJson.decodeFromString<UserProfileDto>(fixture("user"))
        assertEquals("PUBLIC", profile.profileVisibility)
        assertTrue(profile.recentGames.isNotEmpty())

        val stats = HydraJson.decodeFromString<UserStatsDto>(fixture("stats"))
        assertTrue(stats.totalPlayTimeInSeconds.value > 0)

        val library = HydraJson.decodeFromString<UserLibraryDto>(fixture("library"))
        assertTrue(library.library.first().achievementCount > 0)

        val reviews = HydraJson.decodeFromString<UserReviewsResponseDto>(fixture("ureviews"))
        assertTrue(reviews.reviews.all { it.game != null })

        val friends = HydraJson.decodeFromString<UserFriendsDto>(fixture("friends"))
        assertTrue(friends.friends.isNotEmpty() && friends.friends.size <= friends.totalFriends)
    }

    @Test
    fun steamAppDetails() {
        val dto = HydraJson.decodeFromString<Map<String, SteamAppDetailsEnvelopeDto>>(fixture("steam_appdetails"))
        val data = dto.getValue("1030300").data!!
        assertEquals("Team Cherry", data.developers.first())
        assertTrue(data.screenshots.isNotEmpty() && data.movies.isNotEmpty())
    }
}
