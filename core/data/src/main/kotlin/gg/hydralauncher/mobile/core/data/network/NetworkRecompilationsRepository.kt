package gg.hydralauncher.mobile.core.data.network

import gg.hydralauncher.mobile.core.data.di.ApplicationScope
import gg.hydralauncher.mobile.core.data.repository.NotFoundException
import gg.hydralauncher.mobile.core.data.repository.RecompilationsRepository
import gg.hydralauncher.mobile.core.model.RecompilationDetails
import gg.hydralauncher.mobile.core.model.RecompilationReadme
import gg.hydralauncher.mobile.core.model.RecompilationRelease
import gg.hydralauncher.mobile.core.model.RecompilationSummary
import gg.hydralauncher.mobile.core.model.RecompilationTested
import gg.hydralauncher.mobile.core.model.TestedFeature
import gg.hydralauncher.mobile.core.model.TestedFeatureStatus
import gg.hydralauncher.mobile.core.model.TestedLevel
import gg.hydralauncher.mobile.core.network.HydraApi
import gg.hydralauncher.mobile.core.network.model.RecompilationSummaryDto
import gg.hydralauncher.mobile.core.network.model.RecompilationTestedDto
import javax.inject.Inject
import javax.inject.Singleton
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import retrofit2.HttpException

@Singleton
internal class NetworkRecompilationsRepository @Inject constructor(
    private val api: HydraApi,
    featureFlags: FeatureFlags,
    @ApplicationScope scope: CoroutineScope,
) : RecompilationsRepository {

    override val enabled: StateFlow<Boolean> = featureFlags.enabled
        .map { FeatureFlags.RECOMPILATIONS in it }
        .stateIn(scope, SharingStarted.Eagerly, FeatureFlags.RECOMPILATIONS in featureFlags.enabled.value)

    override suspend fun forGame(gameId: String): List<RecompilationSummary> {
        val objectId = launchboxObjectId(gameId) ?: return emptyList()
        return api.gameRecompilations(objectId).map { it.toModel(objectId) }
    }

    override suspend fun details(objectId: String, slug: String): RecompilationDetails {
        val dto = try {
            api.recompilation(objectId, slug)
        } catch (error: HttpException) {
            if (error.code() == NOT_FOUND) throw NotFoundException("Recompilation $slug not found") else throw error
        }
        val summary = RecompilationSummaryDto(dto.slug, dto.name, dto.author, dto.iconUrl, dto.version, dto.tested).toModel(objectId)
        return RecompilationDetails(
            summary = summary,
            repositoryName = dto.repository?.fullName.orEmpty(),
            repositoryUrl = dto.repository?.url?.takeIf { it.startsWith(GITHUB) },
            versionName = dto.versionName,
            releasedAt = dto.releasedAt?.let(::parseInstant)?.takeIf { it > 0 },
            downloadCount = dto.downloadCount,
            stars = dto.stars,
            license = dto.license?.takeIf { it.isNotBlank() },
            systems = dto.systems,
            romRequirement = dto.romRequirement?.takeIf { it.isNotBlank() },
            gameTitle = dto.game?.title.orEmpty(),
            gamePlatform = dto.game?.platform,
            heroUrl = dto.game?.libraryHeroImageUrl,
            reviewCount = dto.reviewCount,
            averageScore = dto.averageScore,
        )
    }

    override suspend fun readme(objectId: String, slug: String, language: String): RecompilationReadme {
        val dto = api.recompilationReadme(objectId, slug, language.take(LANGUAGE_MAX))
        return RecompilationReadme(dto.markdown?.takeIf { it.isNotBlank() }, dto.translatedTo)
    }

    override suspend fun releases(objectId: String, slug: String): List<RecompilationRelease> =
        api.recompilationReleases(objectId, slug).releases.map { release ->
            RecompilationRelease(
                tag = release.tag,
                title = release.name?.takeIf { it.isNotBlank() } ?: release.version ?: release.tag,
                notesMarkdown = release.notesMarkdown?.takeIf { it.isNotBlank() },
                publishedAt = release.publishedAt?.let(::parseInstant)?.takeIf { it > 0 },
                url = release.url?.takeIf { it.startsWith(GITHUB) },
                isLatest = release.isLatest,
                assetCount = release.assets.size,
            )
        }

    private fun launchboxObjectId(gameId: String): String? =
        gameId.takeIf { it.substringBefore(':') == LAUNCHBOX }?.substringAfter(':')?.takeIf { it.isNotBlank() }

    private companion object {
        const val LAUNCHBOX = "launchbox"
        const val GITHUB = "https://github.com/"
        const val LANGUAGE_MAX = 16
        const val NOT_FOUND = 404
    }
}

private fun RecompilationSummaryDto.toModel(objectId: String) = RecompilationSummary(
    objectId = objectId,
    slug = slug,
    name = name.ifBlank { slug },
    author = author,
    iconUrl = iconUrl,
    version = version,
    tested = (tested ?: RecompilationTestedDto()).toModel(),
)

private fun RecompilationTestedDto.toModel() = RecompilationTested(
    level = when (level) {
        "platinum" -> TestedLevel.Platinum
        "gold" -> TestedLevel.Gold
        "silver" -> TestedLevel.Silver
        "bronze" -> TestedLevel.Bronze
        else -> TestedLevel.Untested
    },
    testedVersion = testedVersion,
    features = features.mapNotNull { feature ->
        val key = when (feature.key) {
            "launch" -> TestedFeature.Launch
            "playtime" -> TestedFeature.Playtime
            "cloudSaves" -> TestedFeature.CloudSaves
            "controllerBigPicture" -> TestedFeature.Controller
            else -> return@mapNotNull null
        }
        val status = when (feature.status) {
            "works" -> TestedFeatureStatus.Works
            "testing" -> TestedFeatureStatus.Testing
            else -> TestedFeatureStatus.Unsupported
        }
        key to status
    },
)
