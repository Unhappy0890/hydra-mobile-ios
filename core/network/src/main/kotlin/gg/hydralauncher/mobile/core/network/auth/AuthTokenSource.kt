package gg.hydralauncher.mobile.core.network.auth

/**
 * The signed-in session's access token, read by [HydraAuthInterceptor]. Both calls may refresh
 * over the network and block while they do, so call them from OkHttp or IO threads only.
 */
interface AuthTokenSource {
    /** The current access token, refreshed first once it's past its expiry; null when signed out. */
    fun accessToken(): String?

    /** The API rejected [rejected]: a newer token to retry with, or null to give up. */
    fun refreshAfterRejection(rejected: String): String?
}
