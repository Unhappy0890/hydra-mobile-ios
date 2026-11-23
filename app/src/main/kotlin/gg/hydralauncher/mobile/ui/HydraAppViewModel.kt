package gg.hydralauncher.mobile.ui

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.ChatRepository
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.FriendsRepository
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.NotificationsRepository
import gg.hydralauncher.mobile.core.data.repository.OfficialChatRepository
import gg.hydralauncher.mobile.core.data.repository.OnboardingRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.DisplayPreferences
import gg.hydralauncher.mobile.core.model.FriendRequest
import javax.inject.Inject
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

/** What the app shows at the top level. The system splash stays up while [Loading]. */
enum class LaunchState { Loading, Onboarding, Main }

@HiltViewModel
class HydraAppViewModel @Inject constructor(
    friendsRepository: FriendsRepository,
    sessionRepository: SessionRepository,
    private val onboardingRepository: OnboardingRepository,
    networkMonitor: NetworkMonitor,
    private val chatRepository: ChatRepository,
    private val officialChatRepository: OfficialChatRepository,
    private val notificationsRepository: NotificationsRepository,
    leaderboardsRepository: LeaderboardsRepository,
    displayPreferencesRepository: DisplayPreferencesRepository,
    chatMessageSound: ChatMessageSound,
) : ViewModel() {

    init {
        viewModelScope.launch { chatRepository.incomingMessages.collect { chatMessageSound.play() } }
    }

    val displayPreferences: StateFlow<DisplayPreferences> = displayPreferencesRepository.preferences

    val destinations: StateFlow<List<TopLevelDestination>> = leaderboardsRepository.features
        .map { features -> TopLevelDestination.entries.filter { it != TopLevelDestination.Ranking || features.enabled } }
        .stateIn(
            viewModelScope,
            SharingStarted.Eagerly,
            TopLevelDestination.entries.filter { it != TopLevelDestination.Ranking || leaderboardsRepository.features.value.enabled },
        )

    val destinationsKnown: StateFlow<Boolean> = leaderboardsRepository.features
        .map { it.known }
        .stateIn(viewModelScope, SharingStarted.Eagerly, leaderboardsRepository.features.value.known)

    val notificationsBadge: StateFlow<Int> = notificationsRepository.unreadCount

    /** Received requests and unread messages drive the Friends tab badge. */
    val friendsBadge: StateFlow<Int> = combine(
        friendsRepository.requests,
        chatRepository.totalUnread,
        officialChatRepository.unreadCount,
    ) { requests, unread, official ->
        requests.count { it.direction == FriendRequest.Direction.Received } + unread + official
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), 0)

    /** Messages arrive live only while Hydra is on screen. */
    fun setForeground(foreground: Boolean) {
        chatRepository.setForeground(foreground)
        officialChatRepository.setForeground(foreground)
        if (foreground) viewModelScope.launch { notificationsRepository.refreshCount() }
    }

    /** Onboarding (with the first-entrance splash) until it's finished once, then Main. */
    val launchState: StateFlow<LaunchState> = combine(onboardingRepository.completed, sessionRepository.restored) { completed, restored ->
        when {
            !restored -> LaunchState.Loading
            completed -> LaunchState.Main
            else -> LaunchState.Onboarding
        }
    }.stateIn(viewModelScope, SharingStarted.Eagerly, LaunchState.Loading)

    /** Drives the offline banner; a blip while switching networks doesn't show it. */
    @OptIn(FlowPreview::class)
    val offline: StateFlow<Boolean> = networkMonitor.isOnline
        .map { !it }
        .debounce { offline -> if (offline) OFFLINE_GRACE_MILLIS else 0L }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), false)

    /** Guests get sign-in prompts in place of account-only screens and actions. */
    val signedIn: StateFlow<Boolean> = sessionRepository.signedIn

    /** Signing in lives in onboarding, which a guest skipped. */
    fun signIn() {
        viewModelScope.launch { onboardingRepository.reset() }
    }

    private companion object {
        const val OFFLINE_GRACE_MILLIS = 1_500L
    }
}
