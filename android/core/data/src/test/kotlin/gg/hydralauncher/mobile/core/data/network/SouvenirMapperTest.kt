package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.network.model.SouvenirAchievementDto
import gg.hydralauncher.mobile.core.network.model.SouvenirDto
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class SouvenirMapperTest {

    private val dto = SouvenirDto(
        id = "sv1",
        imageUrl = "https://example.com/shot.jpg",
        capturedAt = 2_000L,
        primaryAchievementName = "GODRICK",
        achievements = listOf(
            SouvenirAchievementDto(name = "MARGIT", displayName = "Margit", description = "Defeated Margit", unlockTime = 500L),
            SouvenirAchievementDto(
                name = "GODRICK",
                displayName = "Shardbearer Godrick",
                description = "Defeated Shardbearer Godrick",
                achievementIcon = "https://example.com/icon.jpg",
                unlockTime = 1_000L,
            ),
        ),
        objectId = "1245620",
        shop = "steam",
        gameTitle = "Elden Ring",
    )

    @Test
    fun mapsThePrimaryAchievementDescriptionAndUnlockTime() {
        val souvenir = dto.toModel()!!

        assertEquals("Shardbearer Godrick", souvenir.achievementName)
        assertEquals("Defeated Shardbearer Godrick", souvenir.achievementDescription)
        assertEquals(1_000L, souvenir.unlockedAt)
        assertEquals(2_000L, souvenir.capturedAt)
    }

    @Test
    fun blankDescriptionAndMissingUnlockTimeFallBack() {
        val souvenir = dto.copy(
            achievements = listOf(SouvenirAchievementDto(name = "GODRICK", displayName = "Shardbearer Godrick", description = "")),
        ).toModel()!!

        assertNull(souvenir.achievementDescription)
        assertEquals(2_000L, souvenir.unlockedAt)
    }
}
