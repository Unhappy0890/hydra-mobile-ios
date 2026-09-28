package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.GameCollection
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.addGameBody
import gg.hydralauncher.mobile.core.network.model.CreateCollectionRequestDto
import gg.hydralauncher.mobile.core.network.model.LibraryGameDto
import gg.hydralauncher.mobile.core.network.model.SetCollectionsRequestDto
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

/**
 * Your Hydra library and collections, as the desktop syncs them (`/profile/games`). Empty when
 * signed out. Edits show at once and are rolled back if the API refuses them.
 */
@Singleton
internal class NetworkLibraryRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    @ApplicationScope scope: CoroutineScope,
) : LibraryRepository {

    private val gameState = MutableStateFlow<List<LibraryGame>>(emptyList())
    private val collectionState = MutableStateFlow<List<GameCollection>>(emptyList())

    override val games: StateFlow<List<LibraryGame>> = gameState.asStateFlow()
    override val collections: Flow<List<GameCollection>> = collectionState.asStateFlow()

    init {
        scope.launch {
            session.signedIn.collectLatest { signedIn ->
                gameState.value = emptyList()
                collectionState.value = emptyList()
                if (signedIn) load()
            }
        }
    }

    override fun isInLibrary(gameId: String): Flow<Boolean> =
        gameState.map { games -> games.any { it.game.id == gameId } }.distinctUntilChanged()

    override suspend fun addToLibrary(game: Game) {
        if (!session.signedIn.value || gameState.value.any { it.game.id == game.id }) return
        val entry = LibraryGame(
            game = game,
            source = librarySource(game.shop, source = null),
            playtimeMinutes = 0,
            lastPlayedAt = null,
            achievementsUnlocked = 0,
            achievementsTotal = 0,
            isFavorite = false,
            collectionIds = emptySet(),
        )
        gameState.update { it + entry }
        if (attempt { api.addGame(addGameBody(game.shop, game.objectId)) } == null) {
            gameState.update { games -> games.filterNot { it.game.id == game.id } }
        }
    }

    override suspend fun removeFromLibrary(gameId: String) {
        val entry = gameState.value.firstOrNull { it.game.id == gameId } ?: return
        gameState.update { games -> games.filterNot { it.game.id == gameId } }
        if (attempt { api.removeGame(entry.game.shop, entry.game.objectId) } == null) {
            gameState.update { it + entry }
        }
    }

    override suspend fun toggleFavorite(gameId: String) {
        val entry = gameState.value.firstOrNull { it.game.id == gameId } ?: return
        val favorite = !entry.isFavorite
        edit(gameId) { it.copy(isFavorite = favorite) }
        val saved = attempt {
            if (favorite) {
                api.favoriteGame(entry.game.shop, entry.game.objectId)
            } else {
                api.unfavoriteGame(entry.game.shop, entry.game.objectId)
            }
        }
        if (saved == null) edit(gameId) { it.copy(isFavorite = entry.isFavorite) }
    }

    override suspend fun createCollection(name: String) {
        val created = attempt { api.createCollection(CreateCollectionRequestDto(name.trim())) } ?: return
        collectionState.update { it + GameCollection(created.id, created.name) }
    }

    override suspend fun setCollections(gameId: String, collectionIds: Set<String>) {
        val entry = gameState.value.firstOrNull { it.game.id == gameId } ?: return
        edit(gameId) { it.copy(collectionIds = collectionIds) }
        val saved = attempt {
            api.setGameCollections(entry.game.shop, entry.game.objectId, SetCollectionsRequestDto(collectionIds.toList()))
        }
        if (saved == null) edit(gameId) { it.copy(collectionIds = entry.collectionIds) }
    }

    override suspend fun sync() {
        if (session.signedIn.value) load()
    }

    private suspend fun load() {
        val games = attempt { allGames(shop = null) } ?: return
        val classics = attempt { allGames(shop = "launchbox") }.orEmpty()
        gameState.value = (games + classics).map(LibraryGameDto::toLibraryGame)
        attempt { api.collections() }?.let { list -> collectionState.value = list.map { GameCollection(it.id, it.name) } }
    }

    private suspend fun allGames(shop: String?): List<LibraryGameDto> {
        val games = mutableListOf<LibraryGameDto>()
        while (true) {
            val page = api.myGames(take = PAGE_SIZE, skip = games.size, shop = shop)
            games += page
            if (page.size < PAGE_SIZE) return games
        }
    }

    private fun edit(gameId: String, transform: (LibraryGame) -> LibraryGame) = gameState.update { games ->
        games.map { if (it.game.id == gameId) transform(it) else it }
    }

    private companion object {
        /** The API's largest page. */
        const val PAGE_SIZE = 100
    }
}
