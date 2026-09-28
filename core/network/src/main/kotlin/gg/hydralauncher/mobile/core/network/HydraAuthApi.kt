package gg.hydralauncher.mobile.core.network

import gg.hydralauncher.mobile.core.network.model.RefreshTokenRequestDto
import gg.hydralauncher.mobile.core.network.model.RefreshTokenResponseDto
import retrofit2.Call
import retrofit2.http.Body
import retrofit2.http.Header
import retrofit2.http.POST

/**
 * Session token endpoints, same contract as the desktop launcher. Both are plain [Call]s run
 * with `execute()` from OkHttp's threads: an async refresh would queue behind the requests
 * waiting on it (OkHttp runs 5 per host) and never start.
 */
interface HydraAuthApi {
    @POST("auth/refresh")
    fun refresh(@Body request: RefreshTokenRequestDto): Call<RefreshTokenResponseDto>

    /** Ends the server session. [authorization] is `Bearer <access token>`; an expired one is accepted. */
    @POST("auth/logout")
    fun logout(@Header("Authorization") authorization: String): Call<Unit>
}
