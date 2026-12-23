package gg.hydralauncher.mobile.feature.leaderboards

import android.content.Context
import android.content.ContextWrapper
import android.content.SharedPreferences
import gg.hydralauncher.mobile.core.data.repository.DisplayPreferencesRepository
import gg.hydralauncher.mobile.core.data.repository.LeaderboardsRepository
import gg.hydralauncher.mobile.core.data.repository.ProfileRepository
import gg.hydralauncher.mobile.core.data.repository.SessionRepository
import gg.hydralauncher.mobile.core.model.LeaderboardBundle
import gg.hydralauncher.mobile.core.model.LeaderboardFeatures
import gg.hydralauncher.mobile.core.model.LeaderboardPeriod
import gg.hydralauncher.mobile.core.model.LeaderboardScope
import gg.hydralauncher.mobile.core.model.MyGameRanking
import gg.hydralauncher.mobile.core.model.UserProfile
import java.lang.reflect.Proxy
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.emptyFlow
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class LeaderboardsViewModelTest {

    private val repository = RecordingLeaderboardsRepository()
    private val stored = InMemorySharedPreferences()

    @Before
    fun setUp() = Dispatchers.setMain(StandardTestDispatcher())

    @After
    fun tearDown() = Dispatchers.resetMain()

    @Test
    fun aStoredAllTimeStillOpensRankingsOnTheWeek() = runTest {
        stored.values["leaderboard_period"] = "AllTime"
        stored.values["leaderboard_scope"] = "Friends"
        val weekAmongFriends = BoardFilters(LeaderboardPeriod.Week, LeaderboardScope.Friends)

        val viewModel = viewModel()
        assertEquals(weekAmongFriends, viewModel.uiState.value.filters)
        advanceUntilIdle()

        assertTrue(viewModel.uiState.value.boards is Load.Ready)
        assertTrue(viewModel.uiState.value.games is Load.Ready)
        assertEquals(listOf(weekAmongFriends), repository.boardRequests)
        assertEquals(listOf(weekAmongFriends), repository.gameRequests)
    }

    @Test
    fun changingTheScopeReloadsAndRemembersIt() = runTest {
        val viewModel = viewModel()
        advanceUntilIdle()

        viewModel.setScope(LeaderboardScope.Friends)
        advanceUntilIdle()

        val expected = listOf(
            BoardFilters(LeaderboardPeriod.Week, LeaderboardScope.Global),
            BoardFilters(LeaderboardPeriod.Week, LeaderboardScope.Friends),
        )
        assertEquals(expected, repository.boardRequests)
        assertEquals(expected, repository.gameRequests)
        assertEquals(expected.last(), viewModel().uiState.value.filters)
    }

    private fun viewModel() = LeaderboardsViewModel(repository, SignedInSession(), EmptyProfiles(), displayPreferences(stored))
}

private fun displayPreferences(stored: SharedPreferences): DisplayPreferencesRepository =
    Class.forName("gg.hydralauncher.mobile.core.data.local.PreferencesDisplayRepository")
        .getConstructor(Context::class.java)
        .newInstance(PreferencesContext(stored)) as DisplayPreferencesRepository

private inline fun <reified T : Any> unfaked(): T =
    Proxy.newProxyInstance(T::class.java.classLoader, arrayOf(T::class.java)) { _, method, _ ->
        error("${method.name} isn't faked")
    } as T

private class PreferencesContext(private val stored: SharedPreferences) : ContextWrapper(null) {
    override fun getSharedPreferences(name: String, mode: Int): SharedPreferences = stored
}

private class InMemorySharedPreferences : SharedPreferences by unfaked() {
    val values = mutableMapOf<String, Any?>()

    override fun getString(key: String, defValue: String?) = values[key] as String? ?: defValue
    override fun getBoolean(key: String, defValue: Boolean) = values[key] as Boolean? ?: defValue
    override fun getLong(key: String, defValue: Long) = values[key] as Long? ?: defValue
    override fun edit(): SharedPreferences.Editor = InMemoryEditor(values)
}

private class InMemoryEditor(private val values: MutableMap<String, Any?>) : SharedPreferences.Editor by unfaked() {
    override fun putString(key: String, value: String?) = apply { values[key] = value }
    override fun putBoolean(key: String, value: Boolean) = apply { values[key] = value }
    override fun putLong(key: String, value: Long) = apply { values[key] = value }
    override fun apply() = Unit
}

private class RecordingLeaderboardsRepository : LeaderboardsRepository by unfaked() {
    val boardRequests = mutableListOf<BoardFilters>()
    val gameRequests = mutableListOf<BoardFilters>()

    override val features = MutableStateFlow(LeaderboardFeatures(known = true, enabled = true, extended = true, reports = true))

    override suspend fun globalBoards(period: LeaderboardPeriod, scope: LeaderboardScope): LeaderboardBundle {
        boardRequests += BoardFilters(period, scope)
        return LeaderboardBundle(metrics = emptyList(), boards = emptyMap())
    }

    override suspend fun myGames(period: LeaderboardPeriod, scope: LeaderboardScope): List<MyGameRanking> {
        gameRequests += BoardFilters(period, scope)
        return emptyList()
    }
}

private class SignedInSession : SessionRepository by unfaked() {
    override val signedIn: StateFlow<Boolean> = MutableStateFlow(true)
}

private class EmptyProfiles : ProfileRepository by unfaked() {
    override val me: Flow<UserProfile> = emptyFlow()
}
