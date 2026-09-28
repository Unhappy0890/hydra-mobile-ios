package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.model.Achievement
import gg.hydralauncher.mobile.core.model.CatalogueCategory
import gg.hydralauncher.mobile.core.model.CatalogueEntry
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameDetails
import gg.hydralauncher.mobile.core.model.GameMedia
import gg.hydralauncher.mobile.core.model.GameStats
import gg.hydralauncher.mobile.core.model.GameSummary
import gg.hydralauncher.mobile.core.model.HowLongToBeatEntry
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewPage
import gg.hydralauncher.mobile.core.model.ReviewSort
import gg.hydralauncher.mobile.core.model.ReviewSummary
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.SteamStoreApi
import gg.hydralauncher.mobile.core.network.model.CatalogueSearchRequestDto
import gg.hydralauncher.mobile.core.network.model.CreateReviewRequestDto
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import retrofit2.HttpException

/**
 * Catalogue backed by the public Hydra API, with Steam store details for text and media,
 * exactly like the desktop's game page. Ownership, friends and your achievement unlocks come
 * from your account when signed in.
 */
@Singleton
internal class NetworkCatalogueRepository @Inject constructor(
    private val api: HydraApi,
    private val steam: SteamStoreApi,
    private val library: LibraryRepository,
    private val friends: FriendsRepository,
    private val account: AccountRepository,
) : CatalogueRepository {

    /** Remote part of a game page; small in-memory cache so back navigation is instant. */
    private data class RemoteDetails(
        val game: Game,
        val media: List<GameMedia>,
        val stats: GameStats?,
        val howLongToBeat: List<HowLongToBeatEntry>,
        val achievements: List<Achievement>,
        val reviews: List<Review>,
        val reviewCount: Int,
        val similar: List<Game>,
    )

    private val detailsCache = ConcurrentHashMap<String, RemoteDetails>()

    private val language: String get() = Locale.getDefault().language

    override fun featured(): Flow<Game?> = flow {
        emit(api.featured(language).firstOrNull()?.toGame())
    }

    override fun catalogue(category: CatalogueCategory, take: Int): Flow<List<CatalogueEntry>> =
        // The API rejects pages smaller than five.
        flow { emit(api.catalogue(category.apiPath, take = take.coerceAtLeast(5), skip = 0).map { it.toGame() }) }
            .withOwnership()

    override fun search(query: String): Flow<List<CatalogueEntry>> {
        val title = query.trim()
        if (title.isEmpty()) return flowOf(emptyList())
        return flow {
            val response = api.search(CatalogueSearchRequestDto(title = title, take = 20, skip = 0))
            emit(response.edges.map { it.toGame() })
        }.withOwnership()
    }

    override fun gameDetails(gameId: String): Flow<GameDetails> =
        combine(
            flow { emit(remoteDetails(gameId)) },
            library.games,
            friends.friends,
            unlocks(gameId),
        ) { remote, owned, friends, unlocked ->
            val entry = owned.firstOrNull { it.game.id == gameId }
            GameDetails(
                game = remote.game,
                inLibrary = entry != null,
                isFavorite = entry?.isFavorite == true,
                media = remote.media,
                stats = remote.stats,
                howLongToBeat = remote.howLongToBeat,
                achievements = remote.achievements.map { achievement ->
                    unlocked[achievement.id]?.let { achievement.copy(unlockedAt = it) } ?: achievement
                },
                achievementsTotal = remote.achievements.size,
                reviewSummary = ReviewSummary(
                    average = remote.stats?.rating,
                    count = remote.stats?.reviewCount ?: remote.reviewCount,
                ),
                reviews = remote.reviews,
                similar = remote.similar,
            )
        }

    override suspend fun reviewPage(gameId: String, sort: ReviewSort, skip: Int, take: Int): ReviewPage {
        val (shop, objectId) = split(gameId)
        val summary = detailsCache[gameId]?.game?.let { GameSummary(it.id, it.title, it.coverUrl) }
        // The API rejects pages smaller than five.
        val size = take.coerceAtLeast(5)
        val page = api.reviews(shop, objectId, sort.apiValue, take = size, skip = skip)
        val next = skip + page.reviews.size
        return ReviewPage(
            reviews = page.reviews.filterNot { it.isBlocked }.map { it.toModel(summary) },
            totalCount = page.totalCount,
            nextSkip = next.takeIf { page.reviews.size >= size && it < page.totalCount },
        )
    }

    override suspend fun submitReview(gameId: String, score: Int, text: String): Boolean {
        val (shop, objectId) = split(gameId)
        attempt { api.postReview(shop, objectId, CreateReviewRequestDto(reviewHtml(text), score)) } ?: return false
        // The page's review list is cached; drop it so the new review shows.
        detailsCache.remove(gameId)
        return true
    }

    private suspend fun remoteDetails(gameId: String): RemoteDetails {
        detailsCache[gameId]?.let { return it }
        val (shop, objectId) = split(gameId)
        return coroutineScope {
            val assets = async { attempt { api.assets(shop, objectId) } }
            val store = async {
                if (shop != "steam") return@async null
                attempt { steam.appDetails(objectId, steamLanguage())[objectId]?.data }
            }
            val stats = async { attempt { api.stats(shop, objectId).toModel() } }
            val hltb = async { attempt { api.howLongToBeat(shop, objectId).orEmpty().map { it.toModel() } }.orEmpty() }
            val achievements = async {
                attempt { api.achievements(shop, objectId, language) }.orEmpty()
            }
            val reviews = async { attempt { api.reviews(shop, objectId, ReviewSort.MostVoted.apiValue) } }
            val similar = async {
                attempt { api.similar(shop, objectId).filter { it.objectId != objectId }.map { it.toGame() } }
                    .orEmpty()
            }

            val assetsDto = assets.await()
            val storeDto = store.await()
            if (assetsDto == null && storeDto == null) throw NotFoundException("Unknown game $gameId")
            val game = detailedGame(shop, objectId, assetsDto, storeDto)
            val summary = GameSummary(game.id, game.title, game.coverUrl)
            val reviewPage = reviews.await()
            RemoteDetails(
                game = game,
                media = storeDto?.toMedia().orEmpty().ifEmpty {
                    listOfNotNull(game.heroUrl).map { GameMedia(GameMedia.Type.Screenshot, it, it, game.title) }
                },
                stats = stats.await(),
                howLongToBeat = hltb.await(),
                achievements = achievements.await().map { it.toModel() },
                reviews = reviewPage?.reviews.orEmpty().filterNot { it.isBlocked }.map { it.toModel(summary) },
                reviewCount = reviewPage?.totalCount ?: 0,
                similar = similar.await(),
            ).also { detailsCache[gameId] = it }
        }
    }

    /** Your unlock times by achievement id; empty until loaded, when signed out, or if you don't own it. */
    private fun unlocks(gameId: String): Flow<Map<String, Long>> = flow {
        emit(emptyMap())
        val me = account.current() ?: return@flow
        val (shop, objectId) = split(gameId)
        val unlocked = attempt { api.unlockedAchievements(me.id, shop, objectId, language) } ?: return@flow
        emit(unlocked.associate { it.name to (it.unlockTime ?: 0L) })
    }

    private fun Flow<List<Game>>.withOwnership(): Flow<List<CatalogueEntry>> =
        combine(library.games.map { owned -> owned.map { it.game.id }.toSet() }) { games, owned ->
            games.map { CatalogueEntry(it, it.id in owned) }
        }

    private fun split(gameId: String): Pair<String, String> {
        val shop = gameId.substringBefore(':', missingDelimiterValue = "")
        val objectId = gameId.substringAfter(':', missingDelimiterValue = "")
        if (shop.isEmpty() || objectId.isEmpty()) throw NotFoundException("Malformed game id $gameId")
        return shop to objectId
    }
}

private val CatalogueCategory.apiPath: String
    get() = when (this) {
        CatalogueCategory.HotNow -> "hot"
        CatalogueCategory.TopOfTheWeek -> "weekly"
        CatalogueCategory.GamesToBeat -> "achievements"
    }

internal fun Throwable.isNotFound(): Boolean =
    this is NotFoundException || (this is HttpException && code() in setOf(400, 404))
