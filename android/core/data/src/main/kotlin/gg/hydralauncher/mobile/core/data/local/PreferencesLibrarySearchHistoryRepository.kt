package gg.hydralauncher.mobile.core.data.local

import android.content.Context
import android.content.SharedPreferences
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.LibrarySearchHistoryRepository
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.updateAndGet
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Recent Library searches on this device, newest first; the desktop keeps them apart from catalogue ones too. */
@Singleton
internal class PreferencesLibrarySearchHistoryRepository @Inject constructor(
    @ApplicationContext private val context: Context,
    @ApplicationScope scope: CoroutineScope,
) : LibrarySearchHistoryRepository {

    private val prefs: SharedPreferences by lazy { context.getSharedPreferences(PREFS, Context.MODE_PRIVATE) }
    private val state = MutableStateFlow<List<String>>(emptyList())

    override val recentSearches: Flow<List<String>> = state.asStateFlow()

    init {
        scope.launch {
            state.value = prefs.getString(KEY, null)?.split(SEPARATOR)?.filter { it.isNotBlank() }.orEmpty()
        }
    }

    override suspend fun add(query: String) {
        val q = query.trim()
        if (q.isEmpty()) return
        save(state.updateAndGet { (listOf(q) + it.filterNot { item -> item.equals(q, ignoreCase = true) }).take(LIMIT) })
    }

    override suspend fun remove(query: String) {
        save(state.updateAndGet { it - query })
    }

    override suspend fun clear() {
        state.value = emptyList()
        save(emptyList())
    }

    private suspend fun save(searches: List<String>) = withContext(Dispatchers.IO) {
        prefs.edit().putString(KEY, searches.joinToString(SEPARATOR)).apply()
    }

    private companion object {
        const val PREFS = "hydra_search"
        const val KEY = "library_recent_searches"
        const val SEPARATOR = "\n"
        const val LIMIT = 10
    }
}
