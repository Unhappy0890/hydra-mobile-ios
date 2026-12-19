package gg.hydralauncher.mobile.core.data.local

import android.content.Context
import android.content.SharedPreferences
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.repository.OnboardingRepository
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext

@Singleton
class PreferencesOnboardingRepository @Inject constructor(
    @ApplicationContext context: Context,
) : OnboardingRepository {

    private val prefs: SharedPreferences = context.getSharedPreferences("hydra_app", Context.MODE_PRIVATE)
    private val state = MutableStateFlow(prefs.getBoolean(KEY_COMPLETED, false))

    override val completed: Flow<Boolean> = state.asStateFlow()

    override suspend fun complete() = setCompleted(true)

    override suspend fun reset() = setCompleted(false)

    private suspend fun setCompleted(completed: Boolean) {
        withContext(Dispatchers.IO) { prefs.edit().putBoolean(KEY_COMPLETED, completed).commit() }
        state.value = completed
    }

    private companion object {
        const val KEY_COMPLETED = "onboarding_completed"
    }
}
