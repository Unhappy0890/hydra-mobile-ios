package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.PushRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.RegisterPushTokenRequestDto
import java.util.Locale
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.withTimeoutOrNull

@Singleton
internal class NetworkPushRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
    private val account: AccountRepository,
    featureFlags: FeatureFlags,
    @ApplicationScope scope: CoroutineScope,
) : PushRepository {

    override val availability: StateFlow<Boolean?> = combine(
        session.restored,
        session.signedIn,
        featureFlags.known,
        featureFlags.enabled,
    ) { restored, signedIn, known, enabled ->
        when {
            !restored -> null
            !signedIn -> false
            !known -> null
            else -> FeatureFlags.PUSH_NOTIFICATIONS in enabled
        }
    }.stateIn(scope, SharingStarted.Eagerly, null)

    override suspend fun register(installationId: String): Boolean = attempt {
        api.registerPushToken(RegisterPushTokenRequestDto(installationId, PLATFORM, Locale.getDefault().toLanguageTag().substringBefore(LANGUAGE_TAG_SEPARATOR)))
    } != null

    override suspend fun signedInUserId(): String? {
        session.restored.first { it }
        if (!session.signedIn.value) return null
        account.me.value?.let { return it.id }
        return withTimeoutOrNull(SAVED_ACCOUNT_WAIT_MILLIS) { account.me.filterNotNull().first() }?.id ?: account.current()?.id
    }

    override fun isCurrentUser(userId: String): Boolean = session.signedIn.value && account.me.value?.id == userId

    private companion object {
        const val PLATFORM = "android"
        const val LANGUAGE_TAG_SEPARATOR = '-'
        const val SAVED_ACCOUNT_WAIT_MILLIS = 1_500L
    }
}
