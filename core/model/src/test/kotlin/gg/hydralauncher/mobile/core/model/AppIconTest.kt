package gg.hydralauncher.mobile.core.model

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AppIconTest {

    private val open = listOf(AppIcon.Default, AppIcon.Hydra, AppIcon.Graphite, AppIcon.Bone, AppIcon.Christmas)
    private val cloud = listOf(AppIcon.Cloud, AppIcon.CloudTeal, AppIcon.CloudDesktop)

    @Test
    fun `everyone can use the open icons`() {
        open.forEach { assertTrue(it.name, it.isAvailable(cloudMember = false, badges = emptySet())) }
    }

    @Test
    fun `cloud icons need a membership and nothing else`() {
        cloud.forEach {
            assertFalse(it.name, it.isAvailable(cloudMember = false, badges = setOf("TESTER_NEO", "HYDRA_2026_RECAP")))
            assertTrue(it.name, it.isAvailable(cloudMember = true, badges = emptySet()))
        }
    }

    @Test
    fun `badge icons need their own badge, not a membership`() {
        assertFalse(AppIcon.Neo.isAvailable(cloudMember = true, badges = setOf("HYDRA_2026_RECAP")))
        assertTrue(AppIcon.Neo.isAvailable(cloudMember = false, badges = setOf("TESTER_NEO")))
        assertFalse(AppIcon.Recap2026.isAvailable(cloudMember = true, badges = setOf("TESTER_NEO")))
        assertTrue(AppIcon.Recap2026.isAvailable(cloudMember = false, badges = setOf("HYDRA_2026_RECAP")))
    }

    @Test
    fun `picker order`() {
        assertEquals(
            listOf("Default", "Hydra", "Graphite", "Bone", "Christmas", "Cloud", "CloudTeal", "CloudDesktop", "Neo", "Recap2026"),
            AppIcon.entries.map { it.name },
        )
    }

    @Test
    fun `signing out falls back from every gated icon`() {
        AppIcon.entries.forEach {
            val expected = if (it in open) it else AppIcon.Default
            assertEquals(it.name, expected, it.keptFor(signedIn = false, cloudMember = null, badges = null))
        }
    }

    @Test
    fun `ended membership falls back from cloud icons only`() {
        cloud.forEach { assertEquals(AppIcon.Default, it.keptFor(signedIn = true, cloudMember = false, badges = null)) }
        assertEquals(AppIcon.Neo, AppIcon.Neo.keptFor(signedIn = true, cloudMember = false, badges = setOf("TESTER_NEO")))
        assertEquals(AppIcon.Christmas, AppIcon.Christmas.keptFor(signedIn = true, cloudMember = false, badges = emptySet()))
    }

    @Test
    fun `missing badge falls back`() {
        assertEquals(AppIcon.Default, AppIcon.Neo.keptFor(signedIn = true, cloudMember = true, badges = setOf("HYDRA_2026_RECAP")))
        assertEquals(AppIcon.Default, AppIcon.Recap2026.keptFor(signedIn = true, cloudMember = true, badges = emptySet()))
        assertEquals(AppIcon.Recap2026, AppIcon.Recap2026.keptFor(signedIn = true, cloudMember = null, badges = setOf("HYDRA_2026_RECAP")))
    }

    @Test
    fun `unconfirmed status keeps the icon`() {
        cloud.forEach { assertEquals(it, it.keptFor(signedIn = true, cloudMember = null, badges = emptySet())) }
        assertEquals(AppIcon.Neo, AppIcon.Neo.keptFor(signedIn = true, cloudMember = false, badges = null))
    }
}
