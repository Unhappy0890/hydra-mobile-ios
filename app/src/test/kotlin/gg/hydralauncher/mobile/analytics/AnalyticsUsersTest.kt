package gg.hydralauncher.mobile.analytics

import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.model.Presence
import gg.hydralauncher.mobile.core.model.ProfileStats
import gg.hydralauncher.mobile.core.model.Relation
import gg.hydralauncher.mobile.core.model.UserProfile
import gg.hydralauncher.mobile.core.model.UserSummary
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test

class AnalyticsUsersTest {
    private val restored = MutableStateFlow(true)
    private val signedIn = MutableStateFlow(false)
    private val me = MutableStateFlow(profile(ProfileRepository.GUEST))

    @Test
    fun signingInWaitsForTheRealAccount() {
        val users = follow {
            signedIn.value = true
            me.value = profile(ProfileRepository.SELF)
            me.value = profile("user-1")
        }

        assertEquals(listOf(SIGNED_OUT, "user-1"), users)
    }

    @Test
    fun restartingSignedInIdentifiesOnlyTheRealAccount() {
        restored.value = false
        signedIn.value = true
        val users = follow {
            restored.value = true
            me.value = profile(ProfileRepository.SELF)
            me.value = profile("user-1")
        }

        assertEquals(listOf("user-1"), users)
    }

    @Test
    fun signingOutAndIntoAnotherAccountSwitchesOnce() {
        signedIn.value = true
        me.value = profile("user-1")
        val users = follow {
            signedIn.value = false
            me.value = profile(ProfileRepository.GUEST)
            signedIn.value = true
            me.value = profile(ProfileRepository.SELF)
            me.value = profile("user-2")
        }

        assertEquals(listOf("user-1", SIGNED_OUT, "user-2"), users)
    }

    private fun follow(changes: () -> Unit): List<String> = runBlocking {
        val users = mutableListOf<String>()
        val job = launch(Dispatchers.Unconfined) { usersOf(restored, signedIn, me).toList(users) }
        changes()
        job.cancel()
        users
    }

    private fun profile(id: String) = UserProfile(
        user = UserSummary(id = id, displayName = "", avatarUrl = null, isCloudSubscriber = false),
        backgroundUrl = null,
        friendCode = null,
        presence = Presence.Unknown,
        currentGame = null,
        stats = ProfileStats(games = 0, playtimeHours = 0, friends = 0),
        relation = Relation.Self,
        recentGames = emptyList(),
        reviews = emptyList(),
        souvenirs = emptyList(),
    )
}
