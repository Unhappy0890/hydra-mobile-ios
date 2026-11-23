package gg.hydralauncher.mobile.core.data.network

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import dagger.hilt.android.qualifiers.ApplicationContext
import gg.hydralauncher.mobile.core.data.repository.NetworkMonitor
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.filter

/** Follows the default network; online once Android has validated that it reaches the internet. */
@Singleton
internal class ConnectivityNetworkMonitor @Inject constructor(
    @ApplicationContext context: Context,
) : NetworkMonitor {

    private val manager = context.getSystemService(ConnectivityManager::class.java)

    private val state = MutableStateFlow(manager?.activeNetwork?.let(manager::getNetworkCapabilities).isOnline())
    override val isOnline: StateFlow<Boolean> = state.asStateFlow()

    private val unmeteredState = MutableStateFlow(isUnmetered())
    override val unmetered: StateFlow<Boolean> = unmeteredState.asStateFlow()

    init {
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) {
                state.value = capabilities.isOnline()
                unmeteredState.value = capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
            }

            override fun onLost(network: Network) {
                state.value = false
                unmeteredState.value = false
            }
        }
        // Without the callback the app still works; it just can't tell when it's offline.
        if (manager == null || runCatching { manager.registerDefaultNetworkCallback(callback) }.isFailure) {
            state.value = true
        }
    }

    override fun isUnmetered(): Boolean {
        val capabilities = manager?.activeNetwork?.let(manager::getNetworkCapabilities) ?: return false
        return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
    }

    private fun NetworkCapabilities?.isOnline(): Boolean =
        this != null &&
            hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
}

/** Runs [block] each time the device comes back online; returns only when cancelled. */
internal suspend fun NetworkMonitor.whenBackOnline(block: suspend () -> Unit) {
    isOnline.drop(1).filter { it }.collect { block() }
}
