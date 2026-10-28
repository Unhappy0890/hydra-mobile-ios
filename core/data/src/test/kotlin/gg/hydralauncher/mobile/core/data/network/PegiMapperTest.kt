package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.model.PegiRating
import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.model.SteamAppDetailsDto
import kotlinx.serialization.decodeFromString
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PegiMapperTest {

    private fun details(ratings: String) = HydraJson.decodeFromString<SteamAppDetailsDto>(
        """{"name":"Elden Ring","steam_appid":1245620,"ratings":$ratings}""",
    )

    @Test
    fun readsAgeAndDescriptors() {
        val dto = details(
            """{"esrb":{"rating":"m"},"pegi":{"rating":"16","descriptors":"Violence\r\nIn-Game Purchases","use_age_gate":"true","required_age":"16"}}""",
        )

        assertEquals(PegiRating(16, listOf("Violence", "In-Game Purchases")), dto.pegiRating())
        assertEquals(16, detailedGame("steam", "1245620", assets = null, steam = dto).pegi?.age)
    }

    @Test
    fun decodesEntitiesAndSkipsBlankDescriptors() {
        val dto = details("""{"pegi":{"rating":"12","descriptors":"Bad Language &amp; Violence\r\n\r\n"}}""")

        assertEquals(listOf("Bad Language & Violence"), dto.pegiRating()?.descriptors)
    }

    @Test
    fun noPegiEntryMeansNoRating() {
        // Silksong's shape: IARC-generated boards only.
        assertNull(details("""{"dejus":{"rating_generated":"1","rating":"6"},"igrs":{"rating":"13"}}""").pegiRating())
        assertNull(details("null").pegiRating())
    }

    @Test
    fun unexpectedShapesAreIgnored() {
        assertNull(details("[]").pegiRating())
        assertNull(details("""{"pegi":{"rating":"rp"}}""").pegiRating())
        assertNull(details("""{"pegi":{"rating":"15"}}""").pegiRating())
        assertNull(details("""{"pegi":"16"}""").pegiRating())
    }
}
