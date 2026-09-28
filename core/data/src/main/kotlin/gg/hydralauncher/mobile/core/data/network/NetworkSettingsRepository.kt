package gg.hydralauncher.mobile.core.data.network

import android.content.Context
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.CloudSubscription
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.UserSettings
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.UpdateProfileRequestDto
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map

/** Profile visibility and Hydra Cloud from your account. */
@Singleton
internal class NetworkSettingsRepository @Inject constructor(
    @ApplicationContext private val context: Context,
    private val api: HydraApi,
    private val account: AccountRepository,
) : SettingsRepository {

    private val appVersion: String by lazy {
        runCatching { context.packageManager.getPackageInfo(context.packageName, 0).versionName }.getOrNull().orEmpty()
    }

    override val settings: Flow<UserSettings> = account.me.map { me ->
        UserSettings(
            profileVisibility = visibilityOf(me?.profileVisibility),
            appVersion = appVersion,
            cloud = me?.cloudExpiresAt()?.let(::CloudSubscription),
        )
    }

    override suspend fun setProfileVisibility(visibility: ProfileVisibility) {
        val previous = account.me.value?.profileVisibility ?: return
        account.update { it.copy(profileVisibility = visibility.apiValue) }
        if (attempt { api.updateProfile(UpdateProfileRequestDto(profileVisibility = visibility.apiValue)) } == null) {
            account.update { it.copy(profileVisibility = previous) }
        }
    }
}
