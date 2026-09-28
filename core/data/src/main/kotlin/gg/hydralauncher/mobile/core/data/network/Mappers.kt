package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.CurrentGame
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameMedia
import gg.hydralauncher.mobile.core.model.GameStats
import gg.hydralauncher.mobile.core.model.GameSummary
import gg.hydralauncher.mobile.core.model.HowLongToBeatEntry
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.LibrarySource
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.RecentGame
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.Souvenir
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.model.AchievementDto
import gg.hydralauncher.mobile.core.network.model.CatalogueSearchResultDto
import gg.hydralauncher.mobile.core.network.model.CurrentGameDto
import gg.hydralauncher.mobile.core.network.model.FriendRequestDto
import gg.hydralauncher.mobile.core.network.model.GameReviewDto
import gg.hydralauncher.mobile.core.network.model.GameStatsDto
import gg.hydralauncher.mobile.core.network.model.HowLongToBeatDto
import gg.hydralauncher.mobile.core.network.model.LibraryGameDto
import gg.hydralauncher.mobile.core.network.model.MeDto
import gg.hydralauncher.mobile.core.network.model.ShopAssetsDto
import gg.hydralauncher.mobile.core.network.model.SouvenirDto
import gg.hydralauncher.mobile.core.network.model.SteamAppDetailsDto
import gg.hydralauncher.mobile.core.network.model.UserFriendDto
import gg.hydralauncher.mobile.core.network.model.UserGameDto
import java.time.Instant
import java.util.Locale

private const val STEAM_ASSETS = "https://shared.steamstatic.com/store_item_assets/steam/apps"

/** Same fallback the desktop uses when an entry has no cover (can 404 for older games). */
internal fun fallbackCover(shop: String, objectId: String, vararg alternatives: String?): String =
    if (shop == "steam") {
        "$STEAM_ASSETS/$objectId/library_600x900_2x.jpg"
    } else {
        alternatives.firstOrNull { !it.isNullOrBlank() }.orEmpty()
    }

internal fun steamHero(objectId: String) = "$STEAM_ASSETS/$objectId/library_hero.jpg"

internal fun ShopAssetsDto.toGame(): Game = Game(
    id = Game.id(shop, objectId),
    title = title,
    coverUrl = coverImageUrl ?: fallbackCover(shop, objectId, libraryImageUrl, iconUrl),
    heroUrl = libraryHeroImageUrl,
    logoUrl = logoImageUrl,
    iconUrl = iconUrl,
    genres = genres,
    description = description?.let(::plainText),
)

internal fun CatalogueSearchResultDto.toGame(): Game = Game(
    id = Game.id(shop, objectId),
    title = title,
    coverUrl = fallbackCover(shop, objectId, libraryImageUrl),
    heroUrl = libraryImageUrl,
    genres = genres,
    developer = developers.firstOrNull(),
    publisher = publishers.firstOrNull(),
    releaseYear = releaseYear,
)

/** Merges Hydra assets (artwork) with Steam store details (text, media). */
internal fun detailedGame(shop: String, objectId: String, assets: ShopAssetsDto?, steam: SteamAppDetailsDto?): Game {
    val releaseDate = steam?.releaseDate?.date?.takeIf { it.isNotBlank() }
    return Game(
        id = Game.id(shop, objectId),
        title = assets?.title ?: steam?.name ?: objectId,
        coverUrl = assets?.coverImageUrl ?: fallbackCover(shop, objectId, assets?.libraryImageUrl, assets?.iconUrl),
        heroUrl = assets?.libraryHeroImageUrl ?: if (shop == "steam") steamHero(objectId) else null,
        logoUrl = assets?.logoImageUrl,
        iconUrl = assets?.iconUrl,
        genres = steam?.genres?.map { it.description }?.takeIf { it.isNotEmpty() } ?: assets?.genres.orEmpty(),
        developer = steam?.developers?.firstOrNull(),
        publisher = steam?.publishers?.firstOrNull(),
        releaseDate = releaseDate,
        releaseYear = releaseDate?.let { Regex("(\\d{4})").find(it)?.value?.toIntOrNull() },
        description = (steam?.shortDescription ?: assets?.description)?.let(::plainText),
    )
}

internal fun SteamAppDetailsDto.toMedia(): List<GameMedia> {
    // Movies without a playable stream are dropped rather than shown as a dead play button.
    val videos = movies.mapNotNull { movie ->
        val stream = movie.hlsH264 ?: movie.mp4?.max ?: movie.mp4?.low ?: return@mapNotNull null
        GameMedia(
            type = GameMedia.Type.Video,
            thumbnailUrl = movie.thumbnail,
            fullUrl = stream,
            title = movie.name,
        )
    }.take(2)
    val shots = screenshots.take(8).mapIndexed { index, shot ->
        GameMedia(GameMedia.Type.Screenshot, shot.pathThumbnail, shot.pathFull, "Screenshot ${index + 1}")
    }
    return videos + shots
}

internal fun GameStatsDto.toModel() = GameStats(
    downloads = downloadCount,
    activePlayers = playerCount,
    rating = averageScore?.takeIf { reviewCount > 0 },
    reviewCount = reviewCount,
)

/** "47½ Hours" → 47.5; "35 Mins" → 0.58. */
internal fun HowLongToBeatDto.toModel(): HowLongToBeatEntry {
    val normalized = duration.replace("½", ".5").trim()
    val amount = Regex("[\\d.]+").find(normalized)?.value?.toDoubleOrNull()
    val hours = when {
        amount == null -> null
        normalized.contains("min", ignoreCase = true) -> amount / 60.0
        else -> amount
    }
    return HowLongToBeatEntry(
        category = title,
        // "28 Hours" → "28 hours"
        durationLabel = duration.replace("Hours", "hours").replace("Hour", "hour").replace("Mins", "mins"),
        hours = hours,
        accuracyPercent = accuracy?.toIntOrNull(),
    )
}

internal fun AchievementDto.toModel() = Achievement(
    id = name,
    name = displayName,
    description = description,
    iconUrl = icon.orEmpty(),
    lockedIconUrl = icongray,
    points = points,
    hidden = hidden,
)

internal fun UserFriendDto.toSummary() = UserSummary(
    id = id,
    displayName = displayName,
    avatarUrl = profileImageUrl,
    isCloudSubscriber = false,
)

internal fun CurrentGameDto.toModel() = CurrentGame(
    game = GameSummary(Game.id(shop, objectId), title, fallbackCover(shop, objectId, coverImageUrl, libraryImageUrl, iconUrl)),
    sessionMinutes = (sessionDurationInSeconds / 60).toInt(),
)

internal fun UserGameDto.toRecentGame(playingNowId: String?) = RecentGame(
    game = GameSummary(
        id = Game.id(shop, objectId),
        title = title,
        coverUrl = customLibraryImageUrl ?: coverImageUrl ?: fallbackCover(shop, objectId, libraryImageUrl, iconUrl),
    ),
    playtimeMinutes = (playTimeInSeconds / 60).toInt(),
    lastPlayedAt = lastTimePlayed?.let(::parseInstant) ?: 0L,
    achievementsUnlocked = unlockedAchievementCount,
    achievementsTotal = achievementCount,
    isPlayingNow = playingNowId == Game.id(shop, objectId),
)

/**
 * Picks the machine translation for the device language when the review was written
 * in another one (the desktop shows translations by default too).
 */
internal fun GameReviewDto.toModel(fallbackGame: GameSummary?, language: String = Locale.getDefault().language): Review {
    val translated = translations[language]?.takeIf { detectedLanguage != null && detectedLanguage != language }
    val gameSummary = game?.let {
        GameSummary(Game.id(it.shop, it.objectId), it.title, fallbackCover(it.shop, it.objectId, it.iconUrl))
    } ?: fallbackGame ?: GameSummary("", "", "")
    return Review(
        id = id,
        author = UserSummary(user.id, user.displayName, user.profileImageUrl, isCloudSubscriber = user.backgroundImageUrl != null),
        game = gameSummary,
        score = score.coerceIn(1, 5),
        playtimeMinutes = ((playTimeInSeconds ?: 0) / 60).toInt(),
        createdAt = parseInstant(createdAt),
        content = translated ?: reviewHtml,
        upvotes = upvotes,
        downvotes = downvotes,
        replyCount = answerCount,
        isTranslated = translated != null,
    )
}

internal fun SouvenirDto.toModel(): Souvenir? {
    val shot = imageUrl ?: return null
    val primary = achievements.firstOrNull { it.name == primaryAchievementName } ?: achievements.firstOrNull()
    val shop = shop ?: "steam"
    val objectId = objectId ?: return null
    return Souvenir(
        id = id ?: "$objectId-$capturedAt",
        game = GameSummary(Game.id(shop, objectId), gameTitle.orEmpty(), fallbackCover(shop, objectId, gameIconUrl)),
        achievementName = primary?.displayName ?: primaryAchievementName.orEmpty(),
        achievementDescription = primary?.description?.takeIf { it.isNotBlank() },
        achievementIconUrl = primary?.achievementIcon ?: gameIconUrl.orEmpty(),
        screenshotUrl = shot,
        likes = likeCount,
        capturedAt = capturedAt,
        unlockedAt = primary?.unlockTime ?: capturedAt,
    )
}

internal fun LibraryGameDto.toLibraryGame() = LibraryGame(
    game = Game(
        id = Game.id(shop, objectId),
        title = title,
        coverUrl = customLibraryImageUrl ?: coverImageUrl ?: fallbackCover(shop, objectId, libraryImageUrl, iconUrl),
        heroUrl = customLibraryHeroImageUrl ?: libraryHeroImageUrl ?: libraryImageUrl,
        logoUrl = logoImageUrl,
        iconUrl = iconUrl,
    ),
    source = librarySource(shop, source),
    playtimeMinutes = (playTimeInSeconds / 60).toInt(),
    lastPlayedAt = lastTimePlayed?.let(::parseInstant)?.takeIf { it > 0 },
    achievementsUnlocked = unlockedAchievementCount,
    achievementsTotal = achievementCount,
    isFavorite = isFavorite,
    collectionIds = collectionIds.toSet(),
)

/** Epic and LaunchBox (classics) by shop; Steam when imported from Steam; otherwise played on PC through Hydra. */
internal fun librarySource(shop: String, source: String?): LibrarySource = when {
    shop == "epic" -> LibrarySource.Epic
    shop == "launchbox" -> LibrarySource.Classics
    source == "steam" -> LibrarySource.Steam
    else -> LibrarySource.Pc
}

internal fun UserFriendDto.toFriend() = Friend(
    user = toSummary(),
    presence = when {
        currentGame != null -> Presence.InGame
        isOnline == true -> Presence.Online
        else -> Presence.Offline
    },
    currentGame = currentGame?.toModel(),
)

internal fun FriendRequestDto.toModel() = FriendRequest(
    id = id,
    user = UserSummary(id, displayName, profileImageUrl, isCloudSubscriber = false),
    direction = if (type == "SENT") FriendRequest.Direction.Sent else FriendRequest.Direction.Received,
    createdAt = createdAt?.let(::parseInstant) ?: 0L,
)

/** When Hydra Cloud runs out, or null without an active plan. */
internal fun MeDto.cloudExpiresAt(now: Long = System.currentTimeMillis()): Long? =
    subscription?.expiresAt?.let(::parseInstant)?.takeIf { it > now }

internal fun MeDto.toSummary() = UserSummary(id, displayName, profileImageUrl, isCloudSubscriber = cloudExpiresAt() != null)

internal fun visibilityOf(value: String?): ProfileVisibility = when (value) {
    "FRIENDS" -> ProfileVisibility.FriendsOnly
    "PRIVATE" -> ProfileVisibility.Private
    else -> ProfileVisibility.Public
}

internal val ProfileVisibility.apiValue: String
    get() = when (this) {
        ProfileVisibility.Public -> "PUBLIC"
        ProfileVisibility.FriendsOnly -> "FRIENDS"
        ProfileVisibility.Private -> "PRIVATE"
    }

internal fun parseInstant(value: String): Long =
    runCatching { Instant.parse(value).toEpochMilli() }.getOrDefault(0L)

private val HtmlTag = Regex("<[^>]+>")
private val NumericEntity = Regex("&#(x?[0-9a-fA-F]+);")
private val NamedEntities = mapOf("&amp;" to "&", "&quot;" to "\"", "&apos;" to "'", "&lt;" to "<", "&gt;" to ">", "&nbsp;" to " ")

/** Plain review text as the HTML the desktop's editor posts: one paragraph per line. */
internal fun reviewHtml(text: String): String = text.trim().lines().joinToString("") { line ->
    val escaped = line.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    "<p>$escaped</p>"
}

/** Steam descriptions are HTML-ish; keep the text, drop tags, decode entities. */
internal fun plainText(html: String): String {
    var text = html.replace(Regex("<br\\s*/?>", RegexOption.IGNORE_CASE), "\n").replace(HtmlTag, "")
    text = NumericEntity.replace(text) { match ->
        val raw = match.groupValues[1]
        val code = if (raw.startsWith("x")) raw.drop(1).toIntOrNull(16) else raw.toIntOrNull()
        code?.let { String(Character.toChars(it)) } ?: match.value
    }
    NamedEntities.forEach { (entity, value) -> text = text.replace(entity, value) }
    return text.trim()
}

/** Steam store language names ("brazilian", "schinese"…) for the device locale. */
internal fun steamLanguage(locale: Locale = Locale.getDefault()): String = when (locale.language) {
    "pt" -> if (locale.country == "BR") "brazilian" else "portuguese"
    "es" -> if (locale.country == "ES") "spanish" else "latam"
    "zh" -> if (locale.country == "TW" || locale.country == "HK") "tchinese" else "schinese"
    "ko" -> "koreana"
    "ja" -> "japanese"
    "fr" -> "french"
    "de" -> "german"
    "it" -> "italian"
    "ru" -> "russian"
    "pl" -> "polish"
    "tr" -> "turkish"
    "uk" -> "ukrainian"
    else -> "english"
}
