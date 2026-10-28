package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.model.BadgeDto
import gg.hydralauncher.mobile.core.network.model.BadgeImageDto
import gg.hydralauncher.mobile.core.network.model.UserBadgeDto
import gg.hydralauncher.mobile.core.network.model.UserProfileDto
import kotlinx.serialization.decodeFromString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class BadgeMapperTest {

    private val catalogue = listOf(
        BadgeDto("TESTER", "Guinea Pig", "Member of the testing team", BadgeImageDto("https://cdn.example/tester.png")),
        BadgeDto("THEME_CREATOR", "First-Time Artist", "Submitted a theme to the store", BadgeImageDto("https://cdn.example/theme.webp")),
        BadgeDto("NO_ART", "No art", "Missing its image", badge = null),
    ).associateBy { it.name }

    private fun user(badges: List<String>, details: List<UserBadgeDto> = emptyList()) =
        UserProfileDto(id = "user0001", displayName = "Mariana", badges = badges, badgesDetails = details)

    @Test
    fun sortsNewestFirstAndReadsUnlockDates() {
        val badges = user(
            badges = listOf("TESTER", "THEME_CREATOR"),
            details = listOf(
                UserBadgeDto("TESTER", "2024-08-12T10:00:00.000Z"),
                UserBadgeDto("THEME_CREATOR", "2025-01-09T18:30:00.000Z"),
            ),
        ).toBadges(catalogue)

        assertEquals(listOf("THEME_CREATOR", "TESTER"), badges.map { it.name })
        assertEquals("First-Time Artist", badges.first().title)
        assertEquals("https://cdn.example/theme.webp", badges.first().imageUrl)
        assertEquals(1_723_456_800_000L, badges.last().unlockedAt)
    }

    @Test
    fun skipsBadgesTheCatalogueCantShow() {
        val badges = user(listOf("TESTER", "RETIRED_BADGE", "NO_ART", "TESTER")).toBadges(catalogue)

        assertEquals(listOf("TESTER"), badges.map { it.name })
        // No badgesDetails entry: the date is unknown rather than wrong.
        assertEquals(0L, badges.single().unlockedAt)
    }

    @Test
    fun decodesTheLiveCatalogueShape() {
        val json = """[{"name":"TESTER","title":"Guinea Pig","description":"Member of the testing team","badge":{"url":"https://cdn.losbroxas.org/badge_tester_cinza_618fbbc03c.png"}}]"""

        val decoded = HydraJson.decodeFromString<List<BadgeDto>>(json)

        assertTrue(decoded.single().badge?.url?.endsWith(".png") == true)
    }
}
