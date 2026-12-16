import Foundation
import HydraModel

/// In-memory `RecompilationsRepository` with one recompilation for The Witcher 3.
public final class FakeRecompilationsRepository: RecompilationsRepository {
    private let isEnabled: ValueBroadcast<Bool>
    private let summaries: [String: [RecompilationSummary]]
    private let releaseList: [RecompilationRelease]

    public static let sample = RecompilationSummary(
        objectId: "292030", slug: "witcher3-native", name: "The Witcher 3 Native", author: "Hydra Community",
        iconUrl: nil, version: "1.32",
        tested: RecompilationTested(level: .gold, testedVersion: "1.32", features: [
            TestedFeatureEntry(feature: .launch, status: .works),
            TestedFeatureEntry(feature: .cloudSaves, status: .testing),
        ])
    )

    private let faults: FakeFaults

    public init(
        enabled: Bool = true,
        summaries: [String: [RecompilationSummary]] = [FakeData.witcher.id: [FakeRecompilationsRepository.sample]],
        releases: [RecompilationRelease] = [
            RecompilationRelease(tag: "v1.32", title: "Version 1.32", notesMarkdown: "Fixes crashes on launch.", publishedAt: FakeData.now - 10 * FakeData.day, isLatest: true, assetCount: 3),
            RecompilationRelease(tag: "v1.31", title: "Version 1.31", notesMarkdown: nil, publishedAt: FakeData.now - 40 * FakeData.day, isLatest: false, assetCount: 2),
        ],
        faults: FakeFaults = .launch
    ) {
        self.faults = faults
        isEnabled = ValueBroadcast(enabled)
        self.summaries = summaries
        releaseList = releases
    }

    public var enabled: AsyncStream<Bool> { isEnabled.stream() }
    public var currentEnabled: Bool { isEnabled.value }

    public func forGame(gameId: String) async throws -> [RecompilationSummary] { try await faults.check(.recompilations); return summaries[gameId] ?? [] }

    public func details(objectId: String, slug: String) async throws -> RecompilationDetails {
        try await faults.check(.recompilations)
        guard let summary = summaries.values.joined().first(where: { $0.objectId == objectId && $0.slug == slug }) else {
            throw NotFoundError("Recompilation \(slug) not found")
        }
        return RecompilationDetails(
            summary: summary, repositoryName: "hydra/\(slug)", repositoryUrl: "https://github.com/hydra/\(slug)",
            versionName: summary.version, releasedAt: FakeData.now - 10 * FakeData.day, stars: 321,
            license: "MIT", systems: ["Linux", "Windows"], romRequirement: nil, gameTitle: FakeData.witcher.title,
            gamePlatform: nil, heroUrl: FakeData.witcher.heroUrl, reviewCount: 2, averageScore: 4.5
        )
    }

    public func readme(objectId: String, slug: String, language: String) async throws -> RecompilationReadme {
        try await faults.check(.recompilations)
        return RecompilationReadme(markdown: "# \(slug)\n\nA native build.", translatedTo: nil)
    }

    public func releases(objectId: String, slug: String) async throws -> [RecompilationRelease] { try await faults.check(.recompilations); return releaseList }
}
