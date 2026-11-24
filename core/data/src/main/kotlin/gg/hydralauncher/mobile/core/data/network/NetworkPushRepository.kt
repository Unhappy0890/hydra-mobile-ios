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
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.stateIn

@Singleton
internal class NetworkPushRepository @Inject constructor(
    private val api: HydraApi,
    private val session: SessionRepository,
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
        api.registerPushToken(RegisterPushTokenRequestDto(installationId, PLATFORM, Locale.getDefault().toLanguageTag()))
    } != null

    override suspend fun signedInAfterRestore(): Boolean {
        session.restored.first { it }
        return session.signedIn.value
    }

    override fun isSignedIn(): Boolean = session.signedIn.value

    private companion object {
        const val PLATFORM = "android"
    }
}
