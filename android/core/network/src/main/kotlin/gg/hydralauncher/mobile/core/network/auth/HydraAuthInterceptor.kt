package gg.hydralauncher.mobile.core.network.auth

import okhttp3.Authenticator
import okhttp3.Interceptor
import okhttp3.Request
import okhttp3.Response
import okhttp3.Route

/**
 * Signs requests to the Hydra API with the session's Bearer token and, as the client's
 * [Authenticator], refreshes once and retries when the API answers 401 to a signed request.
 *
 * Tokens are refreshed ahead of expiry by [AuthTokenSource.accessToken] rather than on 401:
 * routes where sign-in is optional quietly treat an expired token as anonymous.
 */
class HydraAuthInterceptor(
    private val tokens: AuthTokenSource,
    private val apiHost: String,
) : Interceptor, Authenticator {

    override fun intercept(chain: Interceptor.Chain): Response {
        val request = chain.request()
        if (request.url.host != apiHost || request.header(AUTHORIZATION) != null) return chain.proceed(request)
        val token = tokens.accessToken() ?: return chain.proceed(request)
        return chain.proceed(request.withBearer(token))
    }

    override fun authenticate(route: Route?, response: Response): Request? {
        val request = response.request
        if (response.priorResponse != null || request.url.host != apiHost) return null
        val rejected = request.header(AUTHORIZATION)
            ?.takeIf { it.startsWith(BEARER) }
            ?.removePrefix(BEARER)
            ?: return null
        val fresh = tokens.refreshAfterRejection(rejected) ?: return null
        return request.withBearer(fresh)
    }

    private fun Request.withBearer(token: String): Request =
        newBuilder().header(AUTHORIZATION, BEARER + token).build()

    private companion object {
        const val AUTHORIZATION = "Authorization"
        const val BEARER = "Bearer "
    }
}
