package gg.hydralauncher.mobile.core.model

data class CloudGame(
    val gameId: String,
    val title: String,
    val iconUrl: String?,
    val recompilationSlug: String?,
    val snapshot: CloudSnapshotSummary?,
    val backups: CloudBackupsSummary?,
)

data class CloudSnapshotSummary(
    val fileCount: Int,
    val sizeBytes: Long,
    val updatedAt: Long,
    val hostname: String?,
)

data class CloudBackupsSummary(
    val count: Int,
    val sizeBytes: Long,
)

data class CloudSnapshot(
    val id: String,
    val version: Int,
    val fileCount: Int,
    val sizeBytes: Long,
    val updatedAt: Long,
)

data class CloudBackup(
    val id: String,
    val label: String?,
    val sizeBytes: Long,
    val hostname: String?,
    val downloadOptionTitle: String?,
    val createdAt: Long,
    val isPinned: Boolean,
)

enum class CloudBackupResult { Done, PinLimitReached, PinnedCannotBeDeleted, Failed }

data class CloudGift(
    val id: String,
    val months: Int,
    val messageHtml: String?,
    val buyer: UserSummary?,
    val pendingAcceptance: Boolean,
)
