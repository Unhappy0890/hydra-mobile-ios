import Foundation
import HydraModel
import HydraNetwork

/// Recompilations (community ports) of LaunchBox games. Port of Android's `NetworkRecompilationsRepository`.
public final class NetworkRecompilationsRepository: RecompilationsRepository {
    private static let launchbox = "launchbox"
    private static let github = "https://github.com/"
    private static let languageMax = 16

    private let api: HydraAPI
    private let state: ValueBroadcast<Bool>
    private let observation: Task<Void, Never>

    public init(api: HydraAPI, featureFlags: FeatureFlags) {
        self.api = api
        let state = ValueBroadcast(featureFlags.currentEnabled.contains(FeatureFlags.recompilations))
        self.state = state
        let flags = featureFlags.enabled
        observation = Task {
            for await enabled in flags {
                state.send(enabled.contains(FeatureFlags.recompilations))
            }
        }
    }

    deinit {
        observation.cancel()
    }

    public var enabled: AsyncStream<Bool> { state.stream() }

    public var currentEnabled: Bool { state.value }

    public func forGame(gameId: String) async throws -> [RecompilationSummary] {
        guard let objectId = Self.launchboxObjectId(gameId) else { return [] }
        return try await api.gameRecompilations(objectId: objectId).map { $0.toModel(objectId: objectId) }
    }

    public func details(objectId: String, slug: String) async throws -> RecompilationDetails {
        let dto: RecompilationDetailsDTO
        do {
            dto = try await api.recompilation(objectId: objectId, slug: slug)
        } catch let error as APIError where error.status == 404 {
            throw NotFoundError("Recompilation \(slug) not found")
        }
        let summary = RecompilationSummaryDTO(
            slug: dto.slug, name: dto.name, author: dto.author, iconUrl: dto.iconUrl, version: dto.version, tested: dto.tested
        ).toModel(objectId: objectId)
        return RecompilationDetails(
            summary: summary,
            repositoryName: dto.repository?.fullName ?? "",
            repositoryUrl: dto.repository?.url.flatMap { $0.hasPrefix(Self.github) ? $0 : nil },
            versionName: dto.versionName,
            releasedAt: dto.releasedAt.map(parseInstant).flatMap { $0 > 0 ? $0 : nil },
            stars: dto.stars ?? 0,
            license: dto.license.nonBlank,
            systems: dto.systems ?? [],
            romRequirement: dto.romRequirement.nonBlank,
            gameTitle: dto.game?.title ?? "",
            gamePlatform: dto.game?.platform,
            heroUrl: dto.game?.libraryHeroImageUrl,
            reviewCount: dto.reviewCount ?? 0,
            averageScore: dto.averageScore
        )
    }

    public func readme(objectId: String, slug: String, language: String) async throws -> RecompilationReadme {
        let dto = try await api.recompilationReadme(objectId: objectId, slug: slug, language: String(language.prefix(Self.languageMax)))
        return RecompilationReadme(markdown: dto.markdown.nonBlank, translatedTo: dto.translatedTo)
    }

    public func releases(objectId: String, slug: String) async throws -> [RecompilationRelease] {
        try await api.recompilationReleases(objectId: objectId, slug: slug).releases?.map { release in
            RecompilationRelease(
                tag: release.tag,
                title: release.name.nonBlank ?? release.version ?? release.tag,
                notesMarkdown: release.notesMarkdown.nonBlank,
                publishedAt: release.publishedAt.map(parseInstant).flatMap { $0 > 0 ? $0 : nil },
                isLatest: release.isLatest ?? false,
                assetCount: release.assets?.count ?? 0
            )
        } ?? []
    }

    /// `launchbox:123` gives `123`; any other shop, or a blank id, gives nil.
    static func launchboxObjectId(_ gameId: String) -> String? {
        guard gameId.substringBefore(":") == launchbox else { return nil }
        // Kotlin's `substringAfter(':')` returns the whole string when there is no colon.
        let after = gameId.firstIndex(of: ":").map { String(gameId[gameId.index(after: $0)...]) } ?? gameId
        return after.nonBlank
    }
}

extension RecompilationSummaryDTO {
    func toModel(objectId: String) -> RecompilationSummary {
        RecompilationSummary(
            objectId: objectId,
            slug: slug,
            name: name.flatMap { $0.isBlank ? nil : $0 } ?? slug,
            author: author ?? "",
            iconUrl: iconUrl,
            version: version,
            tested: (tested ?? RecompilationTestedDTO()).toModel()
        )
    }
}

extension RecompilationTestedDTO {
    func toModel() -> RecompilationTested {
        let level: TestedLevel = switch self.level {
        case "platinum": .platinum
        case "gold": .gold
        case "silver": .silver
        case "bronze": .bronze
        default: .untested
        }
        let features: [TestedFeatureEntry] = (self.features ?? []).compactMap { feature in
            let key: TestedFeature
            switch feature.key {
            case "launch": key = .launch
            case "playtime": key = .playtime
            case "cloudSaves": key = .cloudSaves
            case "controllerBigPicture": key = .controller
            default: return nil
            }
            let status: TestedFeatureStatus = switch feature.status {
            case "works": .works
            case "testing": .testing
            default: .unsupported
            }
            return TestedFeatureEntry(feature: key, status: status)
        }
        return RecompilationTested(level: level, testedVersion: testedVersion, features: features)
    }
}
