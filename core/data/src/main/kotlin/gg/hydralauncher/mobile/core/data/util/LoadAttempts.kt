package gg.hydralauncher.mobile.core.data.util

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.filter
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.update

class LoadAttempts {
    private data class Attempt(val number: Int, val quiet: Boolean)

    private val attempts = MutableStateFlow(Attempt(0, quiet = false))

    fun retry() = attempts.update { Attempt(it.number + 1, quiet = false) }

    fun refreshQuietly() = attempts.update { Attempt(it.number + 1, quiet = true) }

    @OptIn(ExperimentalCoroutinesApi::class)
    fun <T> load(source: () -> Flow<T>): Flow<LoadState<T>> = attempts.flatMapLatest { attempt ->
        source().asLoadState().filter { state -> !attempt.quiet || state is LoadState.Success }
    }
}
