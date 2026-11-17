package gg.hydralauncher.mobile.core.network.model

import kotlinx.serialization.Serializable

@Serializable
data class CloudSavesUsageDto(
    val cloudSaves: List<CloudSaveUsageDto> = emptyList(),
)

@Serializable
data class CloudSaveUsageDto(
    val objectId: String,
    val shop: String,
    val recompilationSlug: String? = null,
    val title: String? = null,
    val iconUrl: String? = null,
    val fileCount: Int = 0,
    val totalSizeBytes: Long = 0,
    val version: Int = 0,
    val platform: String? = null,
    val hostname: String? = null,
    val updatedAt: String? = null,
)

@Serializable
data class SubscriptionUsageDto(
    val gameArtifacts: Map<String, GameArtifactsUsageDto> = emptyMap(),
)

@Serializable
data class GameArtifactsUsageDto(
    val objectId: String,
    val shop: String,
    val iconUrl: String? = null,
    val artifactsLengthInBytes: Long = 0,
    val backupCount: Int = 0,
)

@Serializable
data class CloudSnapshotDto(
    val id: String,
    val version: Int = 0,
    val createdAt: String? = null,
    val updatedAt: String? = null,
    val fileCount: Int = 0,
    val totalSizeBytes: Long = 0,
)

@Serializable
data class GameArtifactDto(
    val id: String,
    val artifactLengthInBytes: Long = 0,
    val hostname: String? = null,
    val downloadCount: Int = 0,
    val createdAt: String? = null,
    val updatedAt: String? = null,
    val downloadOptionTitle: String? = null,
    val label: String? = null,
    val isFrozen: Boolean = false,
)

@Serializable
data class GameArtifactLabelDto(val label: String)

@Serializable
data class CloudGiftDto(
    val id: String,
    val durationMonths: Int = 0,
    val message: String? = null,
    val status: String = "",
    val buyer: CloudGiftUserDto? = null,
)

@Serializable
data class CloudGiftUserDto(
    val id: String,
    val displayName: String = "",
    val profileImageUrl: String? = null,
)
