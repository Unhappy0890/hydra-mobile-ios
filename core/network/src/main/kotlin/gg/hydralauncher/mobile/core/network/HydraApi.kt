package gg.hydralauncher.mobile.core.network

import gg.hydralauncher.mobile.core.network.model.AchievementDto
import gg.hydralauncher.mobile.core.network.model.AnswerFriendRequestDto
import gg.hydralauncher.mobile.core.network.model.CatalogueSearchRequestDto
import gg.hydralauncher.mobile.core.network.model.CatalogueSearchResponseDto
import gg.hydralauncher.mobile.core.network.model.CollectionDto
import gg.hydralauncher.mobile.core.network.model.CreateCollectionRequestDto
import gg.hydralauncher.mobile.core.network.model.CreateReviewRequestDto
import gg.hydralauncher.mobile.core.network.model.FriendRequestDto
import gg.hydralauncher.mobile.core.network.model.GameStatsDto
import gg.hydralauncher.mobile.core.network.model.HowLongToBeatDto
import gg.hydralauncher.mobile.core.network.model.LibraryGameDto
import gg.hydralauncher.mobile.core.network.model.MeDto
import gg.hydralauncher.mobile.core.network.model.ReviewsResponseDto
import gg.hydralauncher.mobile.core.network.model.SearchSuggestionDto
import gg.hydralauncher.mobile.core.network.model.SendFriendRequestDto
import gg.hydralauncher.mobile.core.network.model.SetCollectionsRequestDto
import gg.hydralauncher.mobile.core.network.model.ShopAssetsDto
import gg.hydralauncher.mobile.core.network.model.UserFriendsDto
import gg.hydralauncher.mobile.core.network.model.UserLibraryDto
import gg.hydralauncher.mobile.core.network.model.UserProfileDto
import gg.hydralauncher.mobile.core.network.model.UserReviewsResponseDto
import gg.hydralauncher.mobile.core.network.model.UnlockedAchievementDto
import gg.hydralauncher.mobile.core.network.model.UpdateProfileRequestDto
import gg.hydralauncher.mobile.core.network.model.UserStatsDto
import kotlinx.serialization.json.JsonObject
import okhttp3.ResponseBody
import retrofit2.http.Body
import retrofit2.http.DELETE
import retrofit2.http.GET
import retrofit2.http.PATCH
import retrofit2.http.POST
import retrofit2.http.PUT
import retrofit2.http.Path
import retrofit2.http.Query

/**
 * The Hydra API. Requests carry the session's Bearer token when signed in (see
 * `HydraAuthInterceptor`); the `profile/…` endpoints need it, the rest work anonymously.
 * Lists enforce `5 <= take <= 100` server-side, and paged ones have no defaults.
 * Library, souvenirs and user queries filter by shop with a repeated `shop` param.
 */
interface HydraApi {
    @GET("catalogue/featured")
    suspend fun featured(@Query("language") language: String): List<ShopAssetsDto>

    /** [category] is `hot`, `weekly` or `achievements`. */
    @GET("catalogue/{category}")
    suspend fun catalogue(
        @Path("category") category: String,
        @Query("take") take: Int = 12,
        @Query("skip") skip: Int = 0,
    ): List<ShopAssetsDto>

    @POST("catalogue/search")
    suspend fun search(@Body request: CatalogueSearchRequestDto): CatalogueSearchResponseDto

    @GET("catalogue/search/suggestions")
    suspend fun suggestions(
        @Query("query") query: String,
        @Query("limit") limit: Int = 3,
        @Query("shop") shop: String = "steam",
    ): List<SearchSuggestionDto>

    @GET("catalogue/{shop}/{objectId}/similar")
    suspend fun similar(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("take") take: Int = 9,
    ): List<ShopAssetsDto>

    @GET("games/{shop}/{objectId}/assets")
    suspend fun assets(@Path("shop") shop: String, @Path("objectId") objectId: String): ShopAssetsDto?

    @GET("games/{shop}/{objectId}/stats")
    suspend fun stats(@Path("shop") shop: String, @Path("objectId") objectId: String): GameStatsDto

    @GET("games/{shop}/{objectId}/how-long-to-beat")
    suspend fun howLongToBeat(@Path("shop") shop: String, @Path("objectId") objectId: String): List<HowLongToBeatDto>?

    @GET("games/{shop}/{objectId}/achievements")
    suspend fun achievements(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("language") language: String,
    ): List<AchievementDto>

    /** [sortBy]: newest, oldest, score_high, score_low, most_voted. */
    @GET("games/{shop}/{objectId}/reviews")
    suspend fun reviews(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Query("sortBy") sortBy: String,
        @Query("take") take: Int = 20,
        @Query("skip") skip: Int = 0,
    ): ReviewsResponseDto

    @GET("users/{userId}")
    suspend fun user(
        @Path("userId") userId: String,
        @Query("shop") shops: List<String> = DEFAULT_SHOPS,
    ): UserProfileDto

    @GET("users/{userId}/stats")
    suspend fun userStats(
        @Path("userId") userId: String,
        @Query("shop") shops: List<String> = DEFAULT_SHOPS,
    ): UserStatsDto

    /** [sortBy]: playedRecently, playtime, achievementCount. */
    @GET("users/{userId}/library")
    suspend fun userLibrary(
        @Path("userId") userId: String,
        @Query("take") take: Int = 12,
        @Query("skip") skip: Int = 0,
        @Query("sortBy") sortBy: String = "playedRecently",
        @Query("shop") shops: List<String> = DEFAULT_SHOPS,
    ): UserLibraryDto

    @GET("users/{userId}/reviews")
    suspend fun userReviews(@Path("userId") userId: String): UserReviewsResponseDto

    @GET("users/{userId}/friends")
    suspend fun userFriends(
        @Path("userId") userId: String,
        @Query("take") take: Int = 20,
        @Query("skip") skip: Int = 0,
    ): UserFriendsDto

    /** Returns an empty body when the caller can't see them; decode with [HydraJson]. */
    @GET("users/{userId}/souvenirs")
    suspend fun userSouvenirs(
        @Path("userId") userId: String,
        @Query("take") take: Int = 24,
        @Query("skip") skip: Int = 0,
        @Query("sortBy") sortBy: String = "recent",
        @Query("shop") shops: List<String> = DEFAULT_SHOPS,
        /** Achievement names and descriptions come back in this language; the API defaults to English. */
        @Query("language") language: String? = null,
    ): ResponseBody

    /** Only your unlocked achievements; `[]` when the game isn't in your library. */
    @GET("users/{userId}/games/achievements")
    suspend fun unlockedAchievements(
        @Path("userId") userId: String,
        @Query("shop") shop: String,
        @Query("objectId") objectId: String,
        @Query("language") language: String,
    ): List<UnlockedAchievementDto>

    @POST("games/{shop}/{objectId}/reviews")
    suspend fun postReview(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Body request: CreateReviewRequestDto,
    )

    @POST("users/{userId}/block")
    suspend fun blockUser(@Path("userId") userId: String)

    // Signed-in user.

    @GET("profile/me")
    suspend fun me(): MeDto

    @PATCH("profile")
    suspend fun updateProfile(@Body request: UpdateProfileRequestDto)

    /**
     * Without [shop] the API lists steam and epic games. The live API rejects several `shop`
     * params in one call, so launchbox (classics) takes a call of its own, as on desktop.
     */
    @GET("profile/games")
    suspend fun myGames(
        @Query("take") take: Int = 100,
        @Query("skip") skip: Int = 0,
        @Query("shop") shop: String? = null,
    ): List<LibraryGameDto>

    /** Body needs `playTimeInMilliseconds` and `lastTimePlayed` present, even as null; see `addGameBody`. */
    @POST("profile/games")
    suspend fun addGame(@Body body: JsonObject)

    @DELETE("profile/games/{shop}/{objectId}")
    suspend fun removeGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @PUT("profile/games/{shop}/{objectId}/favorite")
    suspend fun favoriteGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @PUT("profile/games/{shop}/{objectId}/unfavorite")
    suspend fun unfavoriteGame(@Path("shop") shop: String, @Path("objectId") objectId: String)

    @GET("profile/games/collections")
    suspend fun collections(): List<CollectionDto>

    @POST("profile/games/collections")
    suspend fun createCollection(@Body request: CreateCollectionRequestDto): CollectionDto

    @PUT("profile/games/{shop}/{objectId}/collection")
    suspend fun setGameCollections(
        @Path("shop") shop: String,
        @Path("objectId") objectId: String,
        @Body request: SetCollectionsRequestDto,
    )

    @GET("profile/friends")
    suspend fun myFriends(@Query("take") take: Int = 100, @Query("skip") skip: Int = 0): UserFriendsDto

    @GET("profile/friend-requests")
    suspend fun friendRequests(): List<FriendRequestDto>

    @POST("profile/friend-requests")
    suspend fun sendFriendRequest(@Body request: SendFriendRequestDto)

    /** [userId] is the other user's id; only for requests you received. */
    @PATCH("profile/friend-requests/{userId}")
    suspend fun answerFriendRequest(@Path("userId") userId: String, @Body request: AnswerFriendRequestDto)

    /** Cancels a request you sent, or ends a friendship, with [userId]. */
    @DELETE("profile/friend-requests/{userId}")
    suspend fun deleteFriendship(@Path("userId") userId: String)

    companion object {
        val DEFAULT_SHOPS = listOf("steam", "launchbox")
    }
}
