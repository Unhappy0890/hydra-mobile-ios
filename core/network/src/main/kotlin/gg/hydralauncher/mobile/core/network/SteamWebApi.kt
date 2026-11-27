package gg.hydralauncher.mobile.core.network

import gg.hydralauncher.mobile.core.network.model.SteamGameAchievementsEnvelopeDto
import retrofit2.http.GET
import retrofit2.http.Query

interface SteamWebApi {
    @GET("IPlayerService/GetGameAchievements/v1/")
    suspend fun gameAchievements(
        @Query("appid") appId: String,
        @Query("language") language: String,
    ): SteamGameAchievementsEnvelopeDto
}
