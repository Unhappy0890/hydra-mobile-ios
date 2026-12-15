public enum TestedLevel: String, Sendable, CaseIterable { case platinum, gold, silver, bronze, untested }

public enum TestedFeature: String, Sendable, CaseIterable { case launch, playtime, cloudSaves, controller }

public enum TestedFeatureStatus: String, Sendable, CaseIterable { case works, unsupported, testing }

/// Kotlin uses `Pair<TestedFeature, TestedFeatureStatus>`; Swift tuples aren't `Hashable`, so it's a struct.
public struct TestedFeatureEntry: Sendable, Hashable {
    public var feature: TestedFeature
    public var status: TestedFeatureStatus

    public init(feature: TestedFeature, status: TestedFeatureStatus) {
        self.feature = feature
        self.status = status
    }
}

public struct RecompilationTested: Sendable, Hashable {
    public var level: TestedLevel
    public var testedVersion: String?
    public var features: [TestedFeatureEntry]

    public init(level: TestedLevel, testedVersion: String?, features: [TestedFeatureEntry]) {
        self.level = level
        self.testedVersion = testedVersion
        self.features = features
    }

    public var workingCount: Int { features.count(where: { $0.status == .works }) }
}

public struct RecompilationSummary: Sendable, Hashable {
    public var objectId: String
    public var slug: String
    public var name: String
    public var author: String
    public var iconUrl: String?
    public var version: String?
    public var tested: RecompilationTested

    public init(
        objectId: String,
        slug: String,
        name: String,
        author: String,
        iconUrl: String?,
        version: String?,
        tested: RecompilationTested
    ) {
        self.objectId = objectId
        self.slug = slug
        self.name = name
        self.author = author
        self.iconUrl = iconUrl
        self.version = version
        self.tested = tested
    }
}

public struct RecompilationDetails: Sendable, Hashable {
    public var summary: RecompilationSummary
    public var repositoryName: String
    public var repositoryUrl: String?
    public var versionName: String?
    public var releasedAt: Int64?
    public var downloadCount: Int64
    public var stars: Int64
    public var license: String?
    public var systems: [String]
    public var romRequirement: String?
    public var gameTitle: String
    public var gamePlatform: String?
    public var heroUrl: String?
    public var reviewCount: Int
    public var averageScore: Double?

    public init(
        summary: RecompilationSummary,
        repositoryName: String,
        repositoryUrl: String?,
        versionName: String?,
        releasedAt: Int64?,
        downloadCount: Int64,
        stars: Int64,
        license: String?,
        systems: [String],
        romRequirement: String?,
        gameTitle: String,
        gamePlatform: String?,
        heroUrl: String?,
        reviewCount: Int = 0,
        averageScore: Double? = nil
    ) {
        self.summary = summary
        self.repositoryName = repositoryName
        self.repositoryUrl = repositoryUrl
        self.versionName = versionName
        self.releasedAt = releasedAt
        self.downloadCount = downloadCount
        self.stars = stars
        self.license = license
        self.systems = systems
        self.romRequirement = romRequirement
        self.gameTitle = gameTitle
        self.gamePlatform = gamePlatform
        self.heroUrl = heroUrl
        self.reviewCount = reviewCount
        self.averageScore = averageScore
    }
}

public struct RecompilationReadme: Sendable, Hashable {
    public var markdown: String?
    public var translatedTo: String?

    public init(markdown: String?, translatedTo: String?) {
        self.markdown = markdown
        self.translatedTo = translatedTo
    }
}

public struct RecompilationRelease: Sendable, Hashable {
    public var tag: String
    public var title: String
    public var notesMarkdown: String?
    public var publishedAt: Int64?
    public var url: String?
    public var isLatest: Bool
    public var assetCount: Int

    public init(
        tag: String,
        title: String,
        notesMarkdown: String?,
        publishedAt: Int64?,
        url: String?,
        isLatest: Bool,
        assetCount: Int
    ) {
        self.tag = tag
        self.title = title
        self.notesMarkdown = notesMarkdown
        self.publishedAt = publishedAt
        self.url = url
        self.isLatest = isLatest
        self.assetCount = assetCount
    }
}
