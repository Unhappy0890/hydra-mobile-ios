package gg.hydralauncher.mobile.feature.profile

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.navigation.toRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.CatalogueRepository
import gg.hydralauncher.mobile.core.data.repository.CloudRepository
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.LibraryRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.ScreenshotsRepository
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.data.util.LoadAttempts
import gg.hydralauncher.mobile.core.data.util.LoadState
import gg.hydralauncher.mobile.core.model.Friend
import gg.hydralauncher.mobile.core.model.FriendRequest
import gg.hydralauncher.mobile.core.model.Game
import gg.hydralauncher.mobile.core.model.LibraryGame
import gg.hydralauncher.mobile.core.model.ProfileEditResult
import gg.hydralauncher.mobile.core.model.ProfileLibraryPlatform
import gg.hydralauncher.mobile.core.model.ProfileLibrarySort
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.ReportReason
import gg.hydralauncher.mobile.core.model.Review
import gg.hydralauncher.mobile.core.model.ReviewReportReason
import gg.hydralauncher.mobile.core.model.ReviewReportResult
import gg.hydralauncher.mobile.core.model.Screenshot
import gg.hydralauncher.mobile.core.model.ScreenshotChange
import gg.hydralauncher.mobile.core.model.ScreenshotFeatures
import gg.hydralauncher.mobile.core.model.ScreenshotGameFilter
import gg.hydralauncher.mobile.core.model.ScreenshotSort
import gg.hydralauncher.mobile.core.model.ScreenshotsHidden
import gg.hydralauncher.mobile.core.model.Souvenir
import gg.hydralauncher.mobile.core.model.SouvenirSort
import gg.hydralauncher.mobile.core.model.SouvenirsHidden
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.model.Vote
import gg.hydralauncher.mobile.core.model.applying
import gg.hydralauncher.mobile.feature.profile.navigation.ProfileRoute
import javax.inject.Inject
import kotlin.coroutines.cancellation.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.distinctUntilChangedBy
import kotlinx.coroutines.flow.filterIsInstance
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

sealed interface ProfileUiState {
    data object Loading : ProfileUiState
    data object NotFound : ProfileUiState

    /** Network or server failure; the screen offers a retry. */
    data object Error : ProfileUiState
    data class Success(val profile: UserProfile) : ProfileUiState
}

/** The Library tab: pinned games, then the whole library a page at a time. */
data class ProfileLibraryState(
    val sort: ProfileLibrarySort = ProfileLibrarySort.PlayedRecently,
    val platform: ProfileLibraryPlatform = ProfileLibraryPlatform.All,
    val pinned: List<LibraryGame> = emptyList(),
    val games: List<LibraryGame> = emptyList(),
    /** All games matching the filter, when the API says. */
    val total: Int? = null,
    val loading: Boolean = false,
    /** The last page failed; scrolling to the end tries again. */
    val failed: Boolean = false,
    val nextSkip: Int? = 0,
) {
    val endReached: Boolean get() = nextSkip == null
}

/** The Souvenirs tab, a page at a time in the chosen order. */
data class ProfileSouvenirsState(
    val sort: SouvenirSort = SouvenirSort.Recent,
    val souvenirs: List<Souvenir> = emptyList(),
    val total: Int = 0,
    val loading: Boolean = false,
    val nextSkip: Int? = null,
    val hidden: SouvenirsHidden? = null,
    val limitReached: Boolean = false,
    val visibilityNotice: ProfileVisibility? = null,
)

data class ProfileScreenshotsState(
    val screenshots: List<Screenshot> = emptyList(),
    val total: Int? = null,
    val sort: ScreenshotSort = ScreenshotSort.Recent,
    val game: ScreenshotGameFilter? = null,
    val games: List<ScreenshotGameFilter> = emptyList(),
    val hidden: ScreenshotsHidden? = null,
    val nextCursor: String? = null,
    val loading: Boolean = false,
    val failed: Boolean = false,
    val loaded: Boolean = false,
)

/** Everyone in the "View all" friends sheet. */
data class ProfileFriendsState(
    val friends: List<Friend> = emptyList(),
    val total: Int = 0,
    val loading: Boolean = false,
    val failed: Boolean = false,
    val nextSkip: Int? = 0,
)

/** One-off feedback shown as a snackbar. */
enum class ProfileEvent {
    RequestSent,
    RequestCancelled,
    RequestAccepted,
    RequestRefused,
    FriendshipRemoved,
    UserBlocked,
    /** The action wasn't tried: there's no connection. */
    Offline,
    FriendActionFailed,
    SouvenirsLoadFailed,
    LikeFailed,
    ProfileReported,
    SouvenirReported,
    ReportFailed,
    GamePinned,
    GameUnpinned,
    FavoriteAdded,
    FavoriteRemoved,
    /** A pin or favorite change the API refused. */
    LibraryEditFailed,
    SouvenirVisibilityChanged,
    SouvenirDeleted,
    SouvenirEditFailed,
    ProfileSaved,
    ProfileSaveFailed,
    BannerNeedsCloud,
    ImageTooLarge,
    ImageUnsupported,
    ImageUnreadable,
}

@HiltViewModel
class ProfileViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val profileRepository: ProfileRepository,
    private val friendsRepository: FriendsRepository,
    private val libraryRepository: LibraryRepository,
    private val catalogueRepository: CatalogueRepository,
    private val networkMonitor: NetworkMonitor,
    private val screenshotsRepository: ScreenshotsRepository,
    cloudRepository: CloudRepository,
    settingsRepository: SettingsRepository,
    private val displayPreferences: DisplayPreferencesRepository,
) : ViewModel() {

    val cloudActive: StateFlow<Boolean> = cloudRepository.cloudActive

    private val selfId = MutableStateFlow<String?>(null)
    private val acknowledgedNotice = MutableStateFlow<String?>(null)

    val souvenirNotice: StateFlow<ProfileVisibility?> = combine(
        selfId,
        settingsRepository.settings.map { it.souvenirsVisibility },
        cloudActive,
        acknowledgedNotice,
    ) { self, visibility, cloud, acknowledged ->
        visibility?.takeIf { self != null && cloud && it != ProfileVisibility.Public && acknowledged != it.name }
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)

    fun dismissSouvenirNotice() {
        val self = selfId.value ?: return
        val visibility = souvenirNotice.value ?: return
        displayPreferences.acknowledgeSouvenirNotice(self, visibility.name)
        acknowledgedNotice.value = visibility.name
    }

    private val friendActionRunning = MutableStateFlow(false)

    private val route = savedStateHandle.toRoute<ProfileRoute>()
    val initialSouvenirId: String? = route.souvenirId
    private val userId: String = route.userId

    /** The user as the previous screen showed them; the screen shows it while the profile loads. */
    val preview: UserSummary? = route.displayName?.let { name ->
        UserSummary(userId, name, route.avatarUrl, route.isCloudSubscriber)
    }

    /** Bumped by [retry] to re-collect the profile after a failure. */
    private val attempts = LoadAttempts()

    private val refreshingState = MutableStateFlow(false)
    val refreshing: StateFlow<Boolean> = refreshingState.asStateFlow()

    /** Votes and replies made in a review's thread show on the profile's cards too. */
    val uiState: StateFlow<ProfileUiState> = attempts
        .load {
            profileRepository.profile(userId)
                .onEach { refreshingState.value = false }
                .catch { cause ->
                    refreshingState.value = false
                    throw cause
                }
        }
        .combine(combine(catalogueRepository.reviewUpdates, catalogueRepository.deletedReviews, ::Pair)) { state, (updates, removed) ->
            when (state) {
                LoadState.Loading -> ProfileUiState.Loading
                is LoadState.Success -> ProfileUiState.Success(
                    state.data.copy(reviews = state.data.reviews.filterNot { it.id in removed }.map { updates[it.id] ?: it }),
                )
                is LoadState.Error -> if (state.isNotFound) ProfileUiState.NotFound else ProfileUiState.Error
            }
        }
        .stateIn(viewModelScope, SharingStarted.Eagerly, ProfileUiState.Loading)

    private val _library = MutableStateFlow(ProfileLibraryState())
    val library: StateFlow<ProfileLibraryState> = _library.asStateFlow()

    private val _souvenirs = MutableStateFlow(ProfileSouvenirsState())
    val souvenirs: StateFlow<ProfileSouvenirsState> = _souvenirs.asStateFlow()

    private val _screenshots = MutableStateFlow(ProfileScreenshotsState())
    val screenshots: StateFlow<ProfileScreenshotsState> = _screenshots.asStateFlow()

    val screenshotFeatures: StateFlow<ScreenshotFeatures> = screenshotsRepository.features

    private val screenshotOwner = MutableStateFlow<String?>(null)
    private var screenshotJob: Job? = null
    private val likingScreenshots = mutableSetOf<String>()
    private val likingSouvenirs = mutableSetOf<String>()

    private val _friends = MutableStateFlow(ProfileFriendsState())
    val friends: StateFlow<ProfileFriendsState> = _friends.asStateFlow()

    /** Your favourites, for the long-press menu on your own library. */
    val favoriteIds: StateFlow<Set<String>> = libraryRepository.games
        .map { games -> games.filter { it.isFavorite }.flatMapTo(HashSet()) { it.memberIds } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptySet())

    private val eventChannel = Channel<ProfileEvent>(Channel.BUFFERED)
    val events: Flow<ProfileEvent> = eventChannel.receiveAsFlow()

    /** The profile's real id once it loads; "me" resolves to your own. */
    private var ownerId: String? = null
    private var libraryJob: Job? = null
    private var souvenirJob: Job? = null
    private var sortFallback: ProfileSouvenirsState? = null
    private var friendsJob: Job? = null

    init {
        // Each newly loaded profile starts its library and souvenirs over.
        viewModelScope.launch {
            uiState.filterIsInstance<ProfileUiState.Success>()
                .map { it.profile }
                .distinctUntilChangedBy { Triple(it.user.id, it.isPrivate, it.souvenirs to it.souvenirsHidden) }
                .collect { profile ->
                    catalogueRepository.rememberReviews(profile.reviews)
                    val changedUser = ownerId != profile.user.id
                    ownerId = profile.user.id
                    if (profile.relation == Relation.Self && selfId.value != profile.user.id) {
                        acknowledgedNotice.value = displayPreferences.acknowledgedSouvenirNotice(profile.user.id)
                        selfId.value = profile.user.id
                    }
                    screenshotOwner.value = profile.user.id.takeUnless { profile.isPrivate }
                    if (profile.isPrivate) return@collect
                    _souvenirs.value = ProfileSouvenirsState(
                        souvenirs = profile.souvenirs,
                        total = profile.souvenirsTotal,
                        nextSkip = profile.souvenirs.size.takeIf { it < profile.souvenirsTotal },
                        hidden = profile.souvenirsHidden,
                        limitReached = profile.souvenirsLimitReached,
                    )
                    if (changedUser) {
                        _friends.value = ProfileFriendsState()
                        loadLibrary(reset = true)
                    }
                }
        }
    }

    fun retry() = attempts.retry()

    private fun refreshQuietly() = attempts.refreshQuietly()

    fun pullToRefresh() {
        if (refreshingState.value) return
        refreshingState.value = true
        refreshQuietly()
        if ((uiState.value as? ProfileUiState.Success)?.profile?.isPrivate == false) {
            loadLibrary(reset = true, keepShown = true)
            if (screenshotsRepository.features.value.enabled) loadScreenshots(reset = true, keepShown = true)
        }
    }

    init {
        viewModelScope.launch {
            combine(screenshotOwner, screenshotsRepository.features.map { it.enabled }, ::Pair)
                .distinctUntilChanged()
                .collect { (owner, enabled) ->
                    screenshotJob?.cancel()
                    _screenshots.value = ProfileScreenshotsState()
                    if (owner == null || !enabled) return@collect
                    loadScreenshots(reset = true)
                    launch {
                        val games = load { screenshotsRepository.userScreenshotGames(owner) }.orEmpty()
                        _screenshots.update { it.copy(games = games) }
                    }
                }
        }
        viewModelScope.launch {
            screenshotsRepository.changes.collect { change -> applyScreenshotChange(change) }
        }
    }

    fun setScreenshotSort(sort: ScreenshotSort) {
        if (sort == _screenshots.value.sort) return
        _screenshots.update { it.copy(sort = sort) }
        loadScreenshots(reset = true)
    }

    fun setScreenshotGame(game: ScreenshotGameFilter?) {
        if (game == _screenshots.value.game) return
        _screenshots.update { it.copy(game = game) }
        loadScreenshots(reset = true)
    }

    fun loadMoreScreenshots() {
        val state = _screenshots.value
        if (state.loading || state.nextCursor == null) return
        loadScreenshots(reset = false)
    }

    fun retryScreenshots() = loadScreenshots(reset = !_screenshots.value.loaded)

    private fun loadScreenshots(reset: Boolean, keepShown: Boolean = false) {
        val owner = screenshotOwner.value ?: return
        val state = _screenshots.value
        screenshotJob?.cancel()
        _screenshots.update {
            if (reset && !keepShown) it.copy(screenshots = emptyList(), nextCursor = null, loading = true, failed = false, loaded = false) else it.copy(loading = true, failed = false)
        }
        screenshotJob = viewModelScope.launch {
            val page = load { screenshotsRepository.userScreenshots(owner, state.sort, state.game, if (reset) null else state.nextCursor) }
            _screenshots.update {
                when {
                    page == null -> it.copy(loading = false, failed = !keepShown || it.screenshots.isEmpty())
                    reset -> it.copy(
                        screenshots = page.screenshots,
                        total = if (state.game == null) page.total ?: it.total else it.total,
                        hidden = page.hidden,
                        nextCursor = page.nextCursor,
                        loading = false,
                        loaded = true,
                    )
                    else -> it.copy(
                        screenshots = (it.screenshots + page.screenshots).distinctBy { shot -> shot.id },
                        nextCursor = page.nextCursor,
                        loading = false,
                        loaded = true,
                    )
                }
            }
        }
    }

    fun toggleScreenshotLike(screenshot: Screenshot) {
        if (!screenshot.isApproved || !likingScreenshots.add(screenshot.id)) return
        val liked = !screenshot.likedByMe
        replaceScreenshot(screenshot.copy(likedByMe = liked, likes = (screenshot.likes + if (liked) 1 else -1).coerceAtLeast(0)))
        viewModelScope.launch {
            val result = screenshotsRepository.setLiked(screenshot.owner.id, screenshot.id, liked)
            likingScreenshots.remove(screenshot.id)
            val latest = _screenshots.value.screenshots.firstOrNull { it.id == screenshot.id }
            if (result == null) {
                latest?.let { replaceScreenshot(it.copy(likedByMe = screenshot.likedByMe, likes = screenshot.likes)) }
                eventChannel.send(ProfileEvent.LikeFailed)
            } else {
                latest?.let { replaceScreenshot(it.copy(likedByMe = result.likedByMe, likes = result.likes ?: it.likes)) }
            }
        }
    }

    private fun replaceScreenshot(screenshot: Screenshot) {
        applyScreenshotChange(ScreenshotChange.Updated(screenshot))
        screenshotsRepository.publish(screenshot)
    }

    private fun applyScreenshotChange(change: ScreenshotChange) = _screenshots.update { state ->
        val screenshots = state.screenshots.applying(change)
        if (change is ScreenshotChange.GameCleared && change.ownerId == screenshotOwner.value) {
            val isCleared = { filter: ScreenshotGameFilter -> filter.objectId?.let { Game.id(filter.shop, it) } == change.gameId }
            return@update state.copy(
                screenshots = screenshots,
                games = state.games.filterNot(isCleared),
                total = state.total?.minus(change.count)?.coerceAtLeast(0),
            )
        }
        val removed = state.screenshots.size - screenshots.size
        state.copy(screenshots = screenshots, total = state.total?.minus(removed)?.coerceAtLeast(0))
    }

    // Library tab

    fun setLibrarySort(sort: ProfileLibrarySort) {
        if (sort == _library.value.sort) return
        _library.update { it.copy(sort = sort) }
        loadLibrary(reset = true)
    }

    fun setLibraryPlatform(platform: ProfileLibraryPlatform) {
        if (platform == _library.value.platform) return
        _library.update { it.copy(platform = platform) }
        loadLibrary(reset = true)
    }

    fun loadMoreLibrary() = loadLibrary(reset = false)

    private fun loadLibrary(reset: Boolean, keepShown: Boolean = false) {
        val owner = ownerId ?: return
        val current = _library.value
        if (!reset && (current.loading || current.endReached)) return
        val skip = if (reset) 0 else current.nextSkip ?: return
        libraryJob?.cancel()
        // A new filter keeps the pinned row until its first page answers, so it doesn't flicker.
        _library.update {
            if (reset && !keepShown) it.copy(games = emptyList(), total = null, loading = true, failed = false, nextSkip = 0) else it.copy(loading = true, failed = false)
        }
        libraryJob = viewModelScope.launch {
            val page = load { profileRepository.libraryPage(owner, current.sort, current.platform, skip) }
            _library.update { state ->
                if (page == null) {
                    state.copy(loading = false, failed = !keepShown || state.games.isEmpty())
                } else {
                    state.copy(
                        pinned = if (skip == 0) page.pinned else state.pinned,
                        games = if (skip == 0) page.games else (state.games + page.games).distinctBy { it.game.id },
                        total = page.total ?: state.total,
                        loading = false,
                        nextSkip = page.nextSkip,
                    )
                }
            }
        }
    }

    // Souvenirs tab

    fun setSouvenirSort(sort: SouvenirSort) {
        if (sort == _souvenirs.value.sort) return
        val owner = ownerId ?: return
        souvenirJob?.cancel()
        val fallback = sortFallback ?: _souvenirs.value.copy(loading = false)
        sortFallback = fallback
        _souvenirs.update { it.copy(sort = sort, souvenirs = emptyList(), loading = true, nextSkip = null) }
        souvenirJob = viewModelScope.launch {
            val page = load { profileRepository.souvenirPage(owner, sort, skip = 0) }
            sortFallback = null
            if (page == null) {
                _souvenirs.update { fallback.copy(visibilityNotice = it.visibilityNotice) }
                eventChannel.send(ProfileEvent.SouvenirsLoadFailed)
                return@launch
            }
            _souvenirs.update {
                it.copy(souvenirs = page.souvenirs, total = page.total, loading = false, nextSkip = page.nextSkip, hidden = page.hidden, limitReached = page.limitReached)
            }
        }
    }

    fun loadMoreSouvenirs() {
        val owner = ownerId ?: return
        val current = _souvenirs.value
        val skip = current.nextSkip ?: return
        if (current.loading) return
        _souvenirs.update { it.copy(loading = true) }
        souvenirJob = viewModelScope.launch {
            val page = load { profileRepository.souvenirPage(owner, current.sort, skip) }
            _souvenirs.update { state ->
                if (page == null) {
                    state.copy(loading = false)
                } else {
                    state.copy(
                        souvenirs = (state.souvenirs + page.souvenirs).distinctBy { it.id },
                        total = page.total,
                        loading = false,
                        nextSkip = page.nextSkip,
                    )
                }
            }
        }
    }

    /** Likes at once and takes it back if the API refuses, as desktop does. */
    fun toggleSouvenirLike(souvenir: Souvenir) {
        val owner = ownerId ?: return
        if (!networkMonitor.isOnline.value) {
            eventChannel.trySend(ProfileEvent.Offline)
            return
        }
        if (!likingSouvenirs.add(souvenir.id)) return
        val before = _souvenirs.value.souvenirs.firstOrNull { it.id == souvenir.id } ?: souvenir
        val liked = !before.likedByMe
        replaceSouvenir(before.copy(likedByMe = liked, likes = (before.likes + if (liked) 1 else -1).coerceAtLeast(0)))
        viewModelScope.launch {
            try {
                if (!profileRepository.toggleSouvenirLike(owner, souvenir.id)) {
                    replaceSouvenir(before)
                    eventChannel.send(ProfileEvent.LikeFailed)
                }
            } finally {
                likingSouvenirs.remove(souvenir.id)
            }
        }
    }

    fun setSouvenirVisibility(souvenir: Souvenir, visibility: ProfileVisibility) {
        if (!networkMonitor.isOnline.value) {
            eventChannel.trySend(ProfileEvent.Offline)
            return
        }
        val before = _souvenirs.value.souvenirs.firstOrNull { it.id == souvenir.id } ?: souvenir
        replaceSouvenir(before.copy(visibility = visibility))
        act(null) {
            if (profileRepository.setSouvenirVisibility(souvenir.id, visibility)) {
                eventChannel.send(ProfileEvent.SouvenirVisibilityChanged)
            } else {
                replaceSouvenir(before)
                eventChannel.send(ProfileEvent.SouvenirEditFailed)
            }
        }
    }

    fun deleteSouvenir(souvenir: Souvenir) = act(null) {
        if (profileRepository.deleteSouvenir(souvenir.id)) {
            _souvenirs.update { state ->
                state.copy(
                    souvenirs = state.souvenirs.filterNot { it.id == souvenir.id },
                    limitReached = false,
                    total = (state.total - 1).coerceAtLeast(0),
                    nextSkip = state.nextSkip?.minus(1)?.coerceAtLeast(0),
                )
            }
            eventChannel.send(ProfileEvent.SouvenirDeleted)
        } else {
            eventChannel.send(ProfileEvent.SouvenirEditFailed)
        }
    }

    private val _profileSaving = MutableStateFlow(false)
    val profileSaving: StateFlow<Boolean> = _profileSaving.asStateFlow()

    fun saveProfileDetails(displayName: String?, bio: String?) = saveProfile { profileRepository.updateProfileDetails(displayName, bio) }

    fun uploadProfileImage(target: ProfileImageTarget, bytes: ByteArray, mimeType: String) = saveProfile {
        when (target) {
            ProfileImageTarget.Avatar -> profileRepository.uploadProfileImage(bytes, mimeType)
            ProfileImageTarget.Banner -> profileRepository.uploadBanner(bytes, mimeType)
        }
    }

    fun removeBanner() = saveProfile { profileRepository.removeBanner() }

    suspend fun voteReview(review: Review, vote: Vote): Boolean = catalogueRepository.voteReview(review.game.id, review.id, vote)

    suspend fun deleteReview(review: Review): Boolean = catalogueRepository.deleteReview(review.game.id, review.id)

    suspend fun reportReview(review: Review, reason: ReviewReportReason, description: String): ReviewReportResult =
        catalogueRepository.reportReview(review.game.id, review.id, reason, description)

    fun reportPickFailure(result: ProfileEditResult) {
        eventChannel.trySend(if (result == ProfileEditResult.TooLarge) ProfileEvent.ImageTooLarge else ProfileEvent.ImageUnreadable)
    }

    private fun saveProfile(change: suspend () -> ProfileEditResult) {
        if (_profileSaving.value) return
        act(null) {
            if (_profileSaving.value) return@act
            _profileSaving.value = true
            val result = try {
                change()
            } finally {
                _profileSaving.value = false
            }
            eventChannel.send(
                when (result) {
                    ProfileEditResult.Saved -> ProfileEvent.ProfileSaved
                    ProfileEditResult.Failed -> ProfileEvent.ProfileSaveFailed
                    ProfileEditResult.NeedsCloud -> ProfileEvent.BannerNeedsCloud
                    ProfileEditResult.TooLarge -> ProfileEvent.ImageTooLarge
                    ProfileEditResult.Unsupported -> ProfileEvent.ImageUnsupported
                    ProfileEditResult.Unreadable -> ProfileEvent.ImageUnreadable
                },
            )
            if (result == ProfileEditResult.Saved) refreshQuietly()
        }
    }

    private fun replaceSouvenir(souvenir: Souvenir) = _souvenirs.update { state ->
        state.copy(souvenirs = state.souvenirs.map { if (it.id == souvenir.id) souvenir else it })
    }

    // Friends sheet

    fun loadFriends() {
        val owner = ownerId ?: return
        val current = _friends.value
        val skip = current.nextSkip ?: return
        if (current.loading) return
        _friends.update { it.copy(loading = true, failed = false) }
        friendsJob = viewModelScope.launch {
            val page = load { profileRepository.friendPage(owner, skip) }
            _friends.update { state ->
                if (page == null) {
                    state.copy(loading = false, failed = true)
                } else {
                    state.copy(
                        friends = (state.friends + page.friends).distinctBy { it.user.id },
                        total = page.total,
                        loading = false,
                        nextSkip = page.nextSkip,
                    )
                }
            }
        }
    }

    // Reports

    fun reportUser(reason: ReportReason, description: String) = act(null) {
        val sent = profileRepository.reportUser(userId = ownerId ?: userId, reason = reason, description = description)
        eventChannel.send(if (sent) ProfileEvent.ProfileReported else ProfileEvent.ReportFailed)
    }

    fun reportSouvenir(souvenir: Souvenir, reason: ReportReason, description: String) = act(null) {
        val owner = ownerId ?: return@act
        val sent = profileRepository.reportSouvenir(owner, souvenir.id, reason, description)
        eventChannel.send(if (sent) ProfileEvent.SouvenirReported else ProfileEvent.ReportFailed)
    }

    // Your own library, from the long-press menu

    fun togglePinned(game: LibraryGame) = act(null) {
        val pin = !game.isPinned
        if (libraryRepository.setPinned(game.game.id, pin)) {
            eventChannel.send(if (pin) ProfileEvent.GamePinned else ProfileEvent.GameUnpinned)
            loadLibrary(reset = true)
        } else {
            eventChannel.send(ProfileEvent.LibraryEditFailed)
        }
    }

    fun toggleFavorite(game: LibraryGame) = act(null) {
        val favorite = game.game.id !in favoriteIds.value
        if (libraryRepository.toggleFavorite(game.game.id)) {
            eventChannel.send(if (favorite) ProfileEvent.FavoriteAdded else ProfileEvent.FavoriteRemoved)
        } else {
            eventChannel.send(ProfileEvent.LibraryEditFailed)
        }
    }

    // Friend requests

    fun sendRequest() = friendAct(ProfileEvent.RequestSent) {
        friendsRepository.sendRequest(userId)
    }

    fun cancelRequest() = friendAct(ProfileEvent.RequestCancelled) {
        requestFor(FriendRequest.Direction.Sent)?.let { friendsRepository.cancelRequest(it.id) } == true
    }

    fun acceptRequest() = friendAct(ProfileEvent.RequestAccepted) {
        val accepted = requestFor(FriendRequest.Direction.Received)?.let { friendsRepository.acceptRequest(it.id) } == true
        if (accepted && (uiState.value as? ProfileUiState.Success)?.profile?.isPrivate == true) refreshQuietly()
        accepted
    }

    fun refuseRequest() = friendAct(ProfileEvent.RequestRefused) {
        requestFor(FriendRequest.Direction.Received)?.let { friendsRepository.refuseRequest(it.id) } == true
    }

    fun undoFriendship() = friendAct(ProfileEvent.FriendshipRemoved) {
        friendsRepository.undoFriendship(userId)
    }

    fun blockUser() = friendAct(ProfileEvent.UserBlocked) {
        friendsRepository.blockUser(userId)
    }

    private fun friendAct(event: ProfileEvent, block: suspend () -> Boolean) {
        if (!friendActionRunning.compareAndSet(expect = false, update = true)) return
        viewModelScope.launch {
            try {
                if (!networkMonitor.isOnline.value) {
                    eventChannel.send(ProfileEvent.Offline)
                    return@launch
                }
                eventChannel.send(if (block()) event else ProfileEvent.FriendActionFailed)
            } finally {
                friendActionRunning.value = false
            }
        }
    }

    private suspend fun requestFor(direction: FriendRequest.Direction): FriendRequest? =
        friendsRepository.requests.first().firstOrNull { it.user.id == userId && it.direction == direction }

    /** Runs [block] when online, then shows [event] if it has one; offline, says so instead. */
    private fun act(event: ProfileEvent?, block: suspend () -> Unit) {
        viewModelScope.launch {
            if (!networkMonitor.isOnline.value) {
                eventChannel.send(ProfileEvent.Offline)
                return@launch
            }
            block()
            if (event != null) eventChannel.send(event)
        }
    }

    /** A page request; null when it failed, without swallowing cancellation. */
    private suspend fun <T> load(block: suspend () -> T): T? = try {
        block()
    } catch (cancellation: CancellationException) {
        throw cancellation
    } catch (_: Exception) {
        null
    }
}
