package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable

@Serializable
data class RecompilationSummaryDto(
    val slug: String,
    val name: String = "",
    val author: String = "",
    val iconUrl: String? = null,
    val version: String? = null,
    val tested: RecompilationTestedDto? = null,
)

@Serializable
data class RecompilationTestedDto(
    val level: String = "untested",
    val testedVersion: String? = null,
    val isLatestTested: Boolean = false,
    val features: List<RecompilationFeatureDto> = emptyList(),
)

@Serializable
data class RecompilationFeatureDto(
    val key: String,
    val status: String,
)

@Serializable
data class RecompilationDetailsDto(
    val slug: String,
    val name: String = "",
    val author: String = "",
    val iconUrl: String? = null,
    val version: String? = null,
    val tested: RecompilationTestedDto? = null,
    val repository: RecompilationRepositoryDto? = null,
    val versionName: String? = null,
    val releasedAt: String? = null,
    val releaseUrl: String? = null,
    val downloadCount: Long = 0,
    val stars: Long = 0,
    val license: String? = null,
    val systems: List<String> = emptyList(),
    val romRequirement: String? = null,
    val game: RecompilationGameDto? = null,
    val reviewCount: Int = 0,
    val averageScore: Double? = null,
)

@Serializable
data class RecompilationRepositoryDto(
    val fullName: String = "",
    val url: String = "",
)

@Serializable
data class RecompilationGameDto(
    val objectId: String = "",
    val title: String = "",
    val platform: String? = null,
    val iconUrl: String? = null,
    val libraryHeroImageUrl: String? = null,
)

@Serializable
data class RecompilationReadmeDto(
    val repository: String = "",
    val markdown: String? = null,
    val translatedTo: String? = null,
)

@Serializable
data class RecompilationReleasesDto(
    val releases: List<RecompilationReleaseDto> = emptyList(),
)

@Serializable
data class RecompilationReleaseDto(
    val tag: String,
    val version: String? = null,
    val name: String? = null,
    val notesMarkdown: String? = null,
    val publishedAt: String? = null,
    val url: String? = null,
    val isLatest: Boolean = false,
    val assets: List<RecompilationAssetDto> = emptyList(),
)

@Serializable
data class RecompilationAssetDto(
    val name: String = "",
    val os: String? = null,
)
