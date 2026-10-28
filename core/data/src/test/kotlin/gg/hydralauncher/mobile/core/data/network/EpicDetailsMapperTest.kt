package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.model.GameMedia
import gg.hydralauncher.mobile.core.network.HydraJson
import gg.hydralauncher.mobile.core.network.model.EpicShopDetailsDto
import java.util.Locale
import kotlinx.serialization.decodeFromString
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Test

/** `games/epic/{objectId}/shop-details` as the game page reads it. */
class EpicDetailsMapperTest {

    private val defaultLocale = Locale.getDefault()

    @Before
    fun setUp() = Locale.setDefault(Locale.US)

    @After
    fun tearDown() = Locale.setDefault(defaultLocale)

    private val dto = HydraJson.decodeFromString<EpicShopDetailsDto>(
        """{"title":"Alan Wake 2","description":"<p>Saga Anderson arrives in <strong>Bright Falls</strong>.</p>",
            "shortDescription":"A survival horror sequel.","developer":"Remedy Entertainment","publisher":"Epic Games Publishing",
            "genres":["Action","Horror"],"releaseDate":"2023-10-27T00:00:00.000Z","releaseYear":2023,"productSlug":"alan-wake-2",
            "screenshots":["https://img/1.jpg","https://img/2.jpg"],
            "videos":[{"id":"v1","title":"Launch Trailer","thumbnailUrl":"https://img/v1.jpg","url":"https://cdn/v1/manifest.m3u8","contentType":"application/x-mpegURL"},
                      {"id":"v2","title":null,"thumbnailUrl":null,"url":"https://cdn/v2/master.mpd","contentType":"application/dash+xml"}],
            "requirements":{"minimum":"GPU"},"supportedLanguages":["en"],"images":{"cover":"https://img/cover.jpg"},"assets":{}}""",
    )

    @Test
    fun epicStorePageFillsTheGameText() {
        val game = detailedGame("epic", "ns:aw2", assets = null, steam = null, epic = dto)

        assertEquals("epic:ns:aw2", game.id)
        assertEquals("Alan Wake 2", game.title)
        assertEquals("Remedy Entertainment", game.developer)
        assertEquals("Epic Games Publishing", game.publisher)
        assertEquals(listOf("Action", "Horror"), game.genres)
        // Epic's date-time is shown as a date in the device's style.
        assertEquals("Oct 27, 2023", game.releaseDate)
        assertEquals(2023, game.releaseYear)
        // The plain short description, like Steam's, before the long HTML one.
        assertEquals("A survival horror sequel.", game.description)
    }

    @Test
    fun longDescriptionStandsInAsPlainText() {
        val game = detailedGame("epic", "ns:aw2", assets = null, steam = null, epic = dto.copy(shortDescription = " "))

        assertEquals("Saga Anderson arrives in Bright Falls.", game.description)
    }

    @Test
    fun playableTrailersComeFirstThenScreenshots() {
        val media = dto.toMedia()

        // The DASH stream can't play here, so it's left out rather than shown as a dead button.
        assertEquals(
            listOf(
                GameMedia(GameMedia.Type.Video, "https://img/v1.jpg", "https://cdn/v1/manifest.m3u8", "Launch Trailer"),
                GameMedia(GameMedia.Type.Screenshot, "https://img/1.jpg", "https://img/1.jpg", "Screenshot 1"),
                GameMedia(GameMedia.Type.Screenshot, "https://img/2.jpg", "https://img/2.jpg", "Screenshot 2"),
            ),
            media,
        )
    }
}
