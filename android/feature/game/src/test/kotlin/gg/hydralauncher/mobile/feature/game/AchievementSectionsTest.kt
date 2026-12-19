package gg.hydralauncher.mobile.feature.game

import gg.hydralauncher.mobile.core.model.Achievement
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class AchievementSectionsTest {

    private fun achievement(id: String, points: Int?, unlockedAt: Long? = null, hidden: Boolean = false) =
        Achievement(id, id, null, "", null, points, unlockedAt = unlockedAt, hidden = hidden)

    // Game order: arsenal, equipped, bonded, claimed, woven.
    private val achievements = listOf(
        achievement("arsenal", 1540),
        achievement("equipped", 30, unlockedAt = 100),
        achievement("bonded", 920, hidden = true),
        achievement("claimed", 210, unlockedAt = 300),
        achievement("woven", 1210),
    )

    private val defaults = emptyMap<AchievementSectionKind, AchievementSort>()

    @Test
    fun unownedGamesGetOneListInGameOrder() {
        val sections = sectionsOf(achievements, inLibrary = false, AchievementFilter.Unlocked, defaults)

        assertEquals(listOf(AchievementSectionKind.All), sections.map { it.kind })
        assertEquals(achievements.map { it.id }, sections.single().achievements.map { it.id })
    }

    @Test
    fun ownedGamesSplitRecentUnlocksFromEasiestLocked() {
        val sections = sectionsOf(achievements, inLibrary = true, AchievementFilter.All, defaults)

        assertEquals(listOf(AchievementSectionKind.Unlocked, AchievementSectionKind.Locked), sections.map { it.kind })
        assertEquals(listOf("claimed", "equipped"), sections[0].achievements.map { it.id })
        assertEquals(listOf("bonded", "woven", "arsenal"), sections[1].achievements.map { it.id })
    }

    @Test
    fun filtersKeepTheirSectionEvenWhenEmpty() {
        val nothingUnlocked = achievements.map { it.copy(unlockedAt = null) }

        val all = sectionsOf(nothingUnlocked, inLibrary = true, AchievementFilter.All, defaults)
        val unlocked = sectionsOf(nothingUnlocked, inLibrary = true, AchievementFilter.Unlocked, defaults)

        assertEquals(listOf(AchievementSectionKind.Locked), all.map { it.kind })
        assertTrue(unlocked.single().achievements.isEmpty())
    }

    @Test
    fun sortsOutsideASectionsOptionsFallBackToItsDefault() {
        val sections = sectionsOf(
            achievements,
            inLibrary = true,
            AchievementFilter.Locked,
            mapOf(AchievementSectionKind.Locked to AchievementSort.Recent),
        )

        assertEquals(AchievementSort.FewestPoints, sections.single().sort)
    }

    @Test
    fun progressCountsPointsAndTheLatestUnlock() {
        val progress = progressOf(achievements)

        assertEquals(5, progress.total)
        assertEquals(2, progress.unlocked)
        assertEquals(1, progress.hidden)
        assertEquals(240, progress.points)
        assertEquals(3910, progress.maxPoints)
        assertEquals("claimed", progress.latest?.id)
    }
}
