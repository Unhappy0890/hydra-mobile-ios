package gg.hydralauncher.mobile.core.model

enum class TestedLevel { Platinum, Gold, Silver, Bronze, Untested }

enum class TestedFeature { Launch, Playtime, CloudSaves, Controller }

enum class TestedFeatureStatus { Works, Unsupported, Testing }

data class RecompilationTested(
    val level: TestedLevel,
    val testedVersion: String?,
    val features: List<Pair<TestedFeature, TestedFeatureStatus>>,
) {
    val workingCount: Int get() = features.count { it.second == TestedFeatureStatus.Works }
}

data class RecompilationSummary(
    val objectId: String,
    val slug: String,
    val name: String,
    val author: String,
    val iconUrl: String?,
    val version: String?,
    val tested: RecompilationTested,
)

data class RecompilationDetails(
    val summary: RecompilationSummary,
    val repositoryName: String,
    val repositoryUrl: String?,
    val versionName: String?,
    val releasedAt: Long?,
    val downloadCount: Long,
    val stars: Long,
    val license: String?,
    val systems: List<String>,
    val romRequirement: String?,
    val gameTitle: String,
    val gamePlatform: String?,
    val heroUrl: String?,
    val reviewCount: Int = 0,
    val averageScore: Double? = null,
)

data class RecompilationReadme(
    val markdown: String?,
    val translatedTo: String?,
)

data class RecompilationRelease(
    val tag: String,
    val title: String,
    val notesMarkdown: String?,
    val publishedAt: Long?,
    val url: String?,
    val isLatest: Boolean,
    val assetCount: Int,
)
