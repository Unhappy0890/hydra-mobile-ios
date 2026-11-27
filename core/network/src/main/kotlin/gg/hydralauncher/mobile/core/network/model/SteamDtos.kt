package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonElement

/** Steam store `appdetails` (anonymous), the desktop's source for Steam game details. */
@Serializable
data class SteamAppDetailsEnvelopeDto(
    val success: Boolean = false,
    val data: SteamAppDetailsDto? = null,
)

@Serializable
data class SteamAppDetailsDto(
    val name: String,
    @SerialName("steam_appid") val steamAppId: Long,
    @SerialName("short_description") val shortDescription: String? = null,
    @SerialName("about_the_game") val aboutTheGame: String? = null,
    val developers: List<String> = emptyList(),
    val publishers: List<String> = emptyList(),
    val genres: List<SteamGenreDto> = emptyList(),
    val screenshots: List<SteamScreenshotDto> = emptyList(),
    val movies: List<SteamMovieDto> = emptyList(),
    @SerialName("release_date") val releaseDate: SteamReleaseDateDto? = null,
    /**
     * Age ratings keyed by board ("pegi", "esrb", "usk"…), each `{rating, descriptors}`.
     * Kept raw so an unexpected shape drops the ratings, not the whole details payload.
     */
    val ratings: JsonElement? = null,
    @SerialName("controller_support") val controllerSupport: String? = null,
    val categories: List<SteamCategoryDto> = emptyList(),
    @SerialName("supported_languages") val supportedLanguages: String? = null,
    @SerialName("pc_requirements") val pcRequirements: JsonElement? = null,
    @SerialName("content_descriptors") val contentDescriptors: SteamContentDescriptorsDto? = null,
)

@Serializable
data class SteamContentDescriptorsDto(val ids: List<Int> = emptyList())

@Serializable
data class SteamCategoryDto(val id: Int)

@Serializable
data class SteamGenreDto(val id: String? = null, val description: String)

@Serializable
data class SteamScreenshotDto(
    val id: Int,
    @SerialName("path_thumbnail") val pathThumbnail: String,
    @SerialName("path_full") val pathFull: String,
)

@Serializable
data class SteamMovieDto(
    val id: Long,
    val name: String,
    val thumbnail: String,
    val mp4: SteamMovieSourcesDto? = null,
    @SerialName("hls_h264") val hlsH264: String? = null,
)

@Serializable
data class SteamMovieSourcesDto(
    @SerialName("480") val low: String? = null,
    val max: String? = null,
)

@Serializable
data class SteamReleaseDateDto(
    @SerialName("coming_soon") val comingSoon: Boolean = false,
    val date: String? = null,
)

@Serializable
data class SteamGameAchievementsEnvelopeDto(val response: SteamGameAchievementsDto = SteamGameAchievementsDto())

@Serializable
data class SteamGameAchievementsDto(val achievements: List<SteamGameAchievementDto> = emptyList())

@Serializable
data class SteamGameAchievementDto(
    @SerialName("internal_name") val internalName: String,
    @SerialName("localized_desc") val localizedDescription: String? = null,
)
