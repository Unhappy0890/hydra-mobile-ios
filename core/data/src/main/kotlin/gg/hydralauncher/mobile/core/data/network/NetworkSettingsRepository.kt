package gg.hydralauncher.mobile.core.data.network

import android.content.Context
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.data.repository.SettingsRepository
import gg.hydralauncher.mobile.core.model.BlockedUser
import gg.hydralauncher.mobile.core.model.CloudSubscription
import gg.hydralauncher.mobile.core.model.CommentsPolicy
import gg.hydralauncher.mobile.core.model.ProfileVisibility
import gg.hydralauncher.mobile.core.model.UserSettings
import gg.hydralauncher.mobile.core.model.UserSummary
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.MeDto
import gg.hydralauncher.mobile.core.network.model.UpdateProfileRequestDto
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.launch

/** Profile visibility and Hydra Cloud from your account. */
@Singleton
internal class NetworkSettingsRepository @Inject constructor(
    @ApplicationContext private val context: Context,
    private val api: HydraApi,
    private val account: AccountRepository,
    session: SessionRepository,
    network: NetworkMonitor,
    @ApplicationScope scope: CoroutineScope,
) : SettingsRepository {

    private val appVersion: String by lazy {
        runCatching { context.packageManager.getPackageInfo(context.packageName, 0).versionName }.getOrNull().orEmpty()
    }

    private val features = MutableStateFlow<Set<String>>(emptySet())

    init {
        scope.launch {
            session.signedIn.collectLatest { signedIn ->
                if (!signedIn) return@collectLatest
                if (!loadFeatures()) network.whenBackOnline { loadFeatures() }
            }
        }
    }

    private suspend fun loadFeatures(): Boolean {
        val enabled = attempt { api.features() } ?: return false
        features.value = enabled.toSet()
        return true
    }

    override val settings: Flow<UserSettings> = combine(account.me, features) { me, enabled ->
        val screenshots = SCREENSHOTS in enabled
        UserSettings(
            profileVisibility = visibilityOf(me?.profileVisibility),
            appVersion = appVersion,
            cloud = me?.cloudExpiresAt()?.let(::CloudSubscription),
            souvenirsVisibility = me?.souvenirsVisibility?.let(::visibilityOf) ?: ProfileVisibility.Private,
            screenshotsVisibility = me?.screenshotsVisibility?.takeIf { screenshots }?.let(::visibilityOf),
            screenshotCommentsPolicy = me?.screenshotCommentsPolicy
                ?.takeIf { screenshots && SCREENSHOT_COMMENTS in enabled }
                ?.let(::commentsPolicyOf),
            allowCloudGifts = me?.allowCloudGifts ?: true,
        )
    }

    override suspend fun setProfileVisibility(visibility: ProfileVisibility) {
        val previous = account.me.value?.profileVisibility ?: return
        save(UpdateProfileRequestDto(profileVisibility = visibility.apiValue)) { me, saved ->
            me.copy(profileVisibility = if (saved) visibility.apiValue else previous)
        }
    }

    override suspend fun setSouvenirsVisibility(visibility: ProfileVisibility): Boolean =
        account.me.value?.souvenirsVisibility.let { previous ->
            save(UpdateProfileRequestDto(souvenirsVisibility = visibility.apiValue)) { me, saved ->
                me.copy(souvenirsVisibility = if (saved) visibility.apiValue else previous)
            }
        }

    override suspend fun setScreenshotsVisibility(visibility: ProfileVisibility): Boolean =
        account.me.value?.screenshotsVisibility.let { previous ->
            save(UpdateProfileRequestDto(screenshotsVisibility = visibility.apiValue)) { me, saved ->
                me.copy(screenshotsVisibility = if (saved) visibility.apiValue else previous)
            }
        }

    override suspend fun setScreenshotCommentsPolicy(policy: CommentsPolicy): Boolean =
        account.me.value?.screenshotCommentsPolicy.let { previous ->
            save(UpdateProfileRequestDto(screenshotCommentsPolicy = policy.apiValue)) { me, saved ->
                me.copy(screenshotCommentsPolicy = if (saved) policy.apiValue else previous)
            }
        }

    override suspend fun setAllowCloudGifts(allow: Boolean): Boolean =
        account.me.value?.allowCloudGifts.let { previous ->
            save(UpdateProfileRequestDto(allowCloudGifts = allow)) { me, saved ->
                me.copy(allowCloudGifts = if (saved) allow else previous)
            }
        }

    override suspend fun blockedUsers(): List<BlockedUser> {
        val blocked = mutableListOf<BlockedUser>()
        do {
            val page = api.blocks(take = BLOCKS_PAGE_SIZE, skip = blocked.size)
            blocked += page.blocks.map {
                BlockedUser(
                    user = UserSummary(it.id, it.displayName, it.profileImageUrl, isCloudSubscriber = false),
                    blockedAt = it.createdAt?.let(::parseInstant) ?: 0L,
                )
            }
        } while (page.blocks.isNotEmpty() && blocked.size < page.totalBlocks)
        return blocked.sortedByDescending { it.blockedAt }
    }

    override suspend fun unblock(userId: String): Boolean = attempt { api.unblockUser(userId) } != null

    private suspend fun save(request: UpdateProfileRequestDto, apply: (me: MeDto, saved: Boolean) -> MeDto): Boolean {
        if (account.me.value == null) return false
        account.update { apply(it, true) }
        val saved = attempt { api.updateProfile(request) } != null
        if (!saved) account.update { apply(it, false) }
        return saved
    }

    private companion object {
        const val SCREENSHOTS = "SCREENSHOTS"
        const val SCREENSHOT_COMMENTS = "SCREENSHOT_COMMENTS"
        const val BLOCKS_PAGE_SIZE = 100
    }
}
