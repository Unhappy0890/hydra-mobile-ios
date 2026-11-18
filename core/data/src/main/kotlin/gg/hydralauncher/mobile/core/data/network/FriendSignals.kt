package gg.hydralauncher.mobile.core.data.network

import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow

internal sealed interface FriendSignal {
    data class Presence(val friendId: String, val online: Boolean) : FriendSignal
    data object GameSession : FriendSignal
    data object Requests : FriendSignal
}

@Singleton
internal class FriendSignals @Inject constructor() {
    private val flow = MutableSharedFlow<FriendSignal>(extraBufferCapacity = SIGNAL_BUFFER)
    val signals: SharedFlow<FriendSignal> = flow.asSharedFlow()

    fun emit(signal: FriendSignal) {
        flow.tryEmit(signal)
    }

    private companion object {
        const val SIGNAL_BUFFER = 32
    }
}
