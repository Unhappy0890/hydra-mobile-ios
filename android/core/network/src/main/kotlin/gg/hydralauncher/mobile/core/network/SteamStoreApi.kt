package gg.hydralauncher.mobile.core.network

import gg.hydralauncher.mobile.core.network.model.SteamAppDetailsEnvelopeDto
import retrofit2.http.GET
import retrofit2.http.Query

interface SteamStoreApi {
    /** Keyed by app id; [language] uses Steam names ("english", "brazilian", "schinese"…). */
    @GET("api/appdetails")
    suspend fun appDetails(
        @Query("appids") appId: String,
        @Query("l") language: String,
        @Query("cc") countryCode: String = "us",
    ): Map<String, SteamAppDetailsEnvelopeDto>
}
