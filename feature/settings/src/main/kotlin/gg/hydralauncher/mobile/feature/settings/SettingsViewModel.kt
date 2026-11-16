package gg.hydralauncher.mobile.feature.settings

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import dagger.hilt.android.lifecycle.HiltViewModel
import gg.hydralauncher.mobile.core.data.repository.OnboardingRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.CommentsPolicy
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.UserSettings
import gg.hydralauncher.mobile.core.model.UserSummary
import javax.inject.Inject
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

sealed interface SettingsUiState {
    data object Loading : SettingsUiState
    data class Success(
        val me: UserSummary,
        val settings: UserSettings,
        val signedIn: Boolean,
    ) : SettingsUiState
}

@HiltViewModel
class SettingsViewModel @Inject constructor(
    private val settingsRepository: SettingsRepository,
    private val sessionRepository: SessionRepository,
    private val onboardingRepository: OnboardingRepository,
    profileRepository: ProfileRepository,
) : ViewModel() {

    val uiState: StateFlow<SettingsUiState> = combine(
        profileRepository.me,
        settingsRepository.settings,
        sessionRepository.signedIn,
    ) { me, settings, signedIn ->
        SettingsUiState.Success(me = me.user, settings = settings, signedIn = signedIn)
    }.stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), SettingsUiState.Loading)

    private val saveResults = MutableSharedFlow<Boolean>(extraBufferCapacity = 4)
    val saved: SharedFlow<Boolean> = saveResults.asSharedFlow()

    fun setProfileVisibility(visibility: ProfileVisibility) {
        viewModelScope.launch { settingsRepository.setProfileVisibility(visibility) }
    }

    fun setSouvenirsVisibility(visibility: ProfileVisibility) = save { settingsRepository.setSouvenirsVisibility(visibility) }

    fun setScreenshotsVisibility(visibility: ProfileVisibility) = save { settingsRepository.setScreenshotsVisibility(visibility) }

    fun setScreenshotCommentsPolicy(policy: CommentsPolicy) = save { settingsRepository.setScreenshotCommentsPolicy(policy) }

    fun setAllowCloudGifts(allow: Boolean) = save { settingsRepository.setAllowCloudGifts(allow) }

    private fun save(change: suspend () -> Boolean) {
        viewModelScope.launch { saveResults.emit(change()) }
    }

    /** Ends the session; the app then goes back to onboarding. */
    fun signOut() {
        viewModelScope.launch { sessionRepository.signOut() }
    }

    /** Signing in lives in onboarding, which a guest skipped. */
    fun signIn() {
        viewModelScope.launch { onboardingRepository.reset() }
    }
}
