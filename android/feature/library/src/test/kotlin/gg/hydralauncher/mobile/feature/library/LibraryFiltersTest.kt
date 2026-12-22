package gg.hydralauncher.mobile.feature.library

import androidx.compose.ui.unit.dp
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.LibrarySort
import gg.hydralauncher.mobile.core.ui.classicsBadgeLabel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The desktop library's filter and sort rules. */
class LibraryFiltersTest {

    private fun game(
        title: String,
        shop: String = "steam",
        playtime: Int = 0,
        lastPlayed: Long? = null,
        unlocked: Int = 0,
        total: Int = 0,
        favorite: Boolean = false,
        collections: Set<String> = emptySet(),
        steamImport: Boolean = false,
        epicImport: Boolean = false,
        platform: String? = null,
    ) = LibraryGame(
        game = Game(id = "$shop:${title.hashCode()}", title = title, coverUrl = ""),
        playtimeMinutes = playtime,
        lastPlayedAt = lastPlayed,
        achievementsUnlocked = unlocked,
        achievementsTotal = total,
        isFavorite = favorite,
        collectionIds = collections,
        hasSteamImport = steamImport,
        hasEpicImport = epicImport,
        platform = platform,
    )

    private val hades = game("Hades", playtime = 2520, lastPlayed = 300, unlocked = 49, total = 49, steamImport = true, favorite = true)
    private val celeste = game("Celeste", playtime = 45, lastPlayed = 900, unlocked = 4, total = 32, collections = setOf("c1"))
    private val outerWilds = game("Outer Wilds", unlocked = 0, total = 31)
    private val balatro = game("Balatro", playtime = 600, lastPlayed = 900)
    private val patapon = game("Patapon", shop = "launchbox", playtime = 90, platform = "Sony PSP")
    private val shadow = game("Shadow of the Colossus", shop = "launchbox", platform = "Sony Playstation 2")
    private val alanWake = game("Alan Wake 2", shop = "epic", playtime = 570, epicImport = true)
    // An Epic game played through Hydra but no longer in the linked Epic library.
    private val fortnite = game("Fortnite", shop = "epic", playtime = 30)
    private val library = listOf(hades, celeste, outerWilds, balatro, patapon, shadow)

    private fun titles(filters: LibraryFilters, games: List<LibraryGame> = library) = games.filterAndSort(filters).map { it.game.title }

    @Test
    fun categoriesSplitPcSteamEpicAndClassics() {
        val games = library + alanWake + fortnite
        assertEquals(8, titles(LibraryFilters(), games).size)
        assertEquals(
            listOf("Alan Wake 2", "Balatro", "Celeste", "Fortnite", "Hades", "Outer Wilds"),
            titles(LibraryFilters(category = LibraryCategory.Pc), games),
        )
        assertEquals(listOf("Hades"), titles(LibraryFilters(category = LibraryCategory.Pc, sources = setOf(LibrarySource.Steam)), games))
        // Like the desktop's Epic source: imported from the linked Epic library, not just any Epic game.
        assertEquals(listOf("Alan Wake 2"), titles(LibraryFilters(category = LibraryCategory.Pc, sources = setOf(LibrarySource.Epic)), games))
        assertEquals(
            listOf("Hades", "Patapon", "Shadow of the Colossus"),
            titles(LibraryFilters(sources = setOf(LibrarySource.Steam)), games),
        )
        assertEquals(listOf("Patapon", "Shadow of the Colossus"), titles(LibraryFilters(category = LibraryCategory.Classics), games))
    }

    @Test
    fun consolesOnlyNarrowClassics() {
        val psp = setOf("Sony PSP")
        assertEquals(listOf("Patapon"), titles(LibraryFilters(category = LibraryCategory.Classics, consoles = psp)))
        // In All, PC games stay while classics narrow to the picked consoles.
        assertEquals(listOf("Balatro", "Celeste", "Hades", "Outer Wilds", "Patapon"), titles(LibraryFilters(consoles = psp)))
        assertEquals(listOf("Sony Playstation 2", "Sony PSP"), library.consoles())
    }

    @Test
    fun collectionsFilterByFavoritesOrMembership() {
        assertEquals(listOf("Hades"), titles(LibraryFilters(collection = CollectionFilter.Favorites)))
        assertEquals(listOf("Celeste"), titles(LibraryFilters(collection = CollectionFilter.Custom("c1", "Road trip"))))
    }

    @Test
    fun searchIsFuzzyAndIgnoresAccentsAndCase() {
        assertTrue(fuzzyMatches("Hollow Knight", "hk"))
        assertTrue(fuzzyMatches("Pokémon Emerald", "POKEMON"))
        assertTrue(fuzzyMatches("Shadow of the Colossus", "ho"))
        assertFalse(fuzzyMatches("Hades", "sh"))
        assertEquals(listOf("Outer Wilds"), titles(LibraryFilters(query = "outw")))
    }

    @Test
    fun searchSuggestsRecentSearchesAndGamesFromTwoCharacters() {
        fun suggestions(query: String) = LibraryUiState(
            query = query,
            sort = LibrarySort.TitleDesc,
            allGames = library,
            recentSearches = listOf("hades", "Alan", "celeste", "patapon"),
        ).searchSuggestions()
        fun games(query: String) = suggestions(query).games.map { it.game.title }

        assertEquals(listOf("hades", "Alan", "celeste"), suggestions(" ").recents)
        assertTrue(games(" ").isEmpty())
        assertEquals(listOf("hades", "Alan", "patapon"), suggestions("A").recents)
        assertTrue(games("a").isEmpty())
        assertEquals(listOf("Alan"), suggestions("la ").recents)
        assertEquals(listOf("Balatro"), games("la"))
        assertEquals(listOf("Shadow of the Colossus", "Outer Wilds", "Hades"), games("es"))
        assertTrue(suggestions("zz").isEmpty)
    }

    @Test
    fun sortsFollowTheDesktop() {
        assertEquals(
            listOf("Balatro", "Celeste", "Hades", "Outer Wilds", "Patapon", "Shadow of the Colossus"),
            titles(LibraryFilters(sort = LibrarySort.TitleAsc)),
        )
        assertEquals("Shadow of the Colossus", titles(LibraryFilters(sort = LibrarySort.TitleDesc)).first())
        // Latest first, ties A–Z, never played last.
        assertEquals(
            listOf("Balatro", "Celeste", "Hades", "Outer Wilds", "Patapon", "Shadow of the Colossus"),
            titles(LibraryFilters(sort = LibrarySort.RecentlyPlayed)),
        )
        assertEquals(listOf("Hades", "Balatro", "Patapon", "Celeste"), titles(LibraryFilters(sort = LibrarySort.MostPlayed)).take(4))
        // Highest ratio first; games without achievements go last.
        assertEquals(listOf("Hades", "Celeste", "Outer Wilds", "Balatro"), titles(LibraryFilters(sort = LibrarySort.Achievements)).take(4))
    }

    @Test
    fun columnsFollowTheDesktopBreakpoints() {
        assertEquals(3, libraryColumns(LibraryViewMode.Compact, 390.dp))
        assertEquals(2, libraryColumns(LibraryViewMode.Grid, 390.dp))
        assertEquals(1, libraryColumns(LibraryViewMode.Large, 390.dp))
        assertEquals(5, libraryColumns(LibraryViewMode.Compact, 1000.dp))
        assertEquals(4, libraryColumns(LibraryViewMode.Grid, 1000.dp))
        assertEquals(2, libraryColumns(LibraryViewMode.Large, 1000.dp))
        assertEquals(7, libraryColumns(LibraryViewMode.Compact, 1300.dp))
    }

    @Test
    fun consoleBadgesMatchTheDesktop() {
        assertEquals("PS2", classicsBadgeLabel("Sony Playstation 2"))
        assertEquals("PSP", classicsBadgeLabel("Sony PSP"))
        assertEquals("PS", classicsBadgeLabel("Sony Playstation"))
        assertEquals("GC", classicsBadgeLabel("Nintendo GameCube"))
        assertEquals("Wii", classicsBadgeLabel("Nintendo Wii"))
        assertEquals("GBA", classicsBadgeLabel("Nintendo Game Boy Advance"))
        assertEquals("SNES", classicsBadgeLabel("Super Nintendo Entertainment System"))
        assertEquals(null, classicsBadgeLabel("Sega Genesis"))
    }
}
