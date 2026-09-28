package gg.hydralauncher.mobile.core.model

/**
 * A game as known by the Hydra catalogue. [id] is `"<shop>:<objectId>"`, e.g. `"steam:1030300"`.
 * Catalogue lists only carry title, genres and artwork; details fill the rest.
 */
data class Game(
    val id: String,
    val title: String,
    val coverUrl: String,
    val heroUrl: String? = null,
    val logoUrl: String? = null,
    val iconUrl: String? = null,
    val genres: List<String> = emptyList(),
    val developer: String? = null,
    val publisher: String? = null,
    val releaseDate: String? = null,
    val releaseYear: Int? = null,
    val description: String? = null,
) {
    val shop: String get() = id.substringBefore(':')
    val objectId: String get() = id.substringAfter(':')

    /** "Team Cherry · 2025", skipping whatever is unknown. */
    val byline: String get() = listOfNotNull(developer, releaseYear?.toString()).joinToString(" · ")

    companion object {
        fun id(shop: String, objectId: String) = "$shop:$objectId"
    }
}

/** Where a library entry comes from; drives the source filter chips. */
enum class LibrarySource(val label: String) {
    Pc("PC"),
    Steam("Steam"),
    Epic("Epic Games"),
    Classics("Classics"),
}

data class LibraryGame(
    val game: Game,
    val source: LibrarySource,
    val playtimeMinutes: Int,
    val lastPlayedAt: Long?,
    val achievementsUnlocked: Int,
    val achievementsTotal: Int,
    val isFavorite: Boolean,
    val collectionIds: Set<String>,
) {
    val achievementProgress: Float
        get() = if (achievementsTotal == 0) 0f else achievementsUnlocked.toFloat() / achievementsTotal
}

data class GameCollection(
    val id: String,
    val name: String,
)

enum class LibrarySort(val label: String) {
    TitleAsc("Title (A–Z)"),
    TitleDesc("Title (Z–A)"),
    MostPlayed("Most played"),
    RecentlyPlayed("Recently played"),
    Achievements("Achievements"),
}

enum class CatalogueCategory(val label: String) {
    HotNow("Hot now"),
    TopOfTheWeek("Top of the week"),
    GamesToBeat("Games to beat"),
}

/** A catalogue row: a game plus whether the signed-in user already owns it. */
data class CatalogueEntry(
    val game: Game,
    val inLibrary: Boolean,
)
