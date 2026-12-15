import Foundation

public struct RecompilationSummaryDTO: Decodable, Sendable {
    public let slug: String
    public let name: String?
    public let author: String?
    public let iconUrl: String?
    public let version: String?
    public let tested: RecompilationTestedDTO?

    public init(
        slug: String,
        name: String? = nil,
        author: String? = nil,
        iconUrl: String? = nil,
        version: String? = nil,
        tested: RecompilationTestedDTO? = nil
    ) {
        self.slug = slug
        self.name = name
        self.author = author
        self.iconUrl = iconUrl
        self.version = version
        self.tested = tested
    }
}

public struct RecompilationTestedDTO: Decodable, Sendable {
    public let level: String?
    public let testedVersion: String?
    public let isLatestTested: Bool?
    public let features: [RecompilationFeatureDTO]?

    public init(
        level: String? = nil,
        testedVersion: String? = nil,
        isLatestTested: Bool? = nil,
        features: [RecompilationFeatureDTO]? = nil
    ) {
        self.level = level
        self.testedVersion = testedVersion
        self.isLatestTested = isLatestTested
        self.features = features
    }
}

public struct RecompilationFeatureDTO: Decodable, Sendable {
    public let key: String
    public let status: String

    public init(key: String, status: String) {
        self.key = key
        self.status = status
    }
}

public struct RecompilationDetailsDTO: Decodable, Sendable {
    public let slug: String
    public let name: String?
    public let author: String?
    public let iconUrl: String?
    public let version: String?
    public let tested: RecompilationTestedDTO?
    public let repository: RecompilationRepositoryDTO?
    public let versionName: String?
    public let releasedAt: String?
    public let releaseUrl: String?
    public let stars: Int64?
    public let license: String?
    public let systems: [String]?
    public let romRequirement: String?
    public let game: RecompilationGameDTO?
    public let reviewCount: Int?
    public let averageScore: Double?

    public init(
        slug: String,
        name: String? = nil,
        author: String? = nil,
        iconUrl: String? = nil,
        version: String? = nil,
        tested: RecompilationTestedDTO? = nil,
        repository: RecompilationRepositoryDTO? = nil,
        versionName: String? = nil,
        releasedAt: String? = nil,
        releaseUrl: String? = nil,
        stars: Int64? = nil,
        license: String? = nil,
        systems: [String]? = nil,
        romRequirement: String? = nil,
        game: RecompilationGameDTO? = nil,
        reviewCount: Int? = nil,
        averageScore: Double? = nil
    ) {
        self.slug = slug
        self.name = name
        self.author = author
        self.iconUrl = iconUrl
        self.version = version
        self.tested = tested
        self.repository = repository
        self.versionName = versionName
        self.releasedAt = releasedAt
        self.releaseUrl = releaseUrl
        self.stars = stars
        self.license = license
        self.systems = systems
        self.romRequirement = romRequirement
        self.game = game
        self.reviewCount = reviewCount
        self.averageScore = averageScore
    }
}

public struct RecompilationRepositoryDTO: Decodable, Sendable {
    public let fullName: String?
    public let url: String?

    public init(fullName: String? = nil, url: String? = nil) {
        self.fullName = fullName
        self.url = url
    }
}

public struct RecompilationGameDTO: Decodable, Sendable {
    public let objectId: String?
    public let title: String?
    public let platform: String?
    public let iconUrl: String?
    public let libraryHeroImageUrl: String?

    public init(
        objectId: String? = nil,
        title: String? = nil,
        platform: String? = nil,
        iconUrl: String? = nil,
        libraryHeroImageUrl: String? = nil
    ) {
        self.objectId = objectId
        self.title = title
        self.platform = platform
        self.iconUrl = iconUrl
        self.libraryHeroImageUrl = libraryHeroImageUrl
    }
}

public struct RecompilationReadmeDTO: Decodable, Sendable {
    public let repository: String?
    public let markdown: String?
    public let translatedTo: String?

    public init(repository: String? = nil, markdown: String? = nil, translatedTo: String? = nil) {
        self.repository = repository
        self.markdown = markdown
        self.translatedTo = translatedTo
    }
}

public struct RecompilationReleasesDTO: Decodable, Sendable {
    public let releases: [RecompilationReleaseDTO]?

    public init(releases: [RecompilationReleaseDTO]? = nil) {
        self.releases = releases
    }
}

public struct RecompilationReleaseDTO: Decodable, Sendable {
    public let tag: String
    public let version: String?
    public let name: String?
    public let notesMarkdown: String?
    public let publishedAt: String?
    public let url: String?
    public let isLatest: Bool?
    public let assets: [RecompilationAssetDTO]?

    public init(
        tag: String,
        version: String? = nil,
        name: String? = nil,
        notesMarkdown: String? = nil,
        publishedAt: String? = nil,
        url: String? = nil,
        isLatest: Bool? = nil,
        assets: [RecompilationAssetDTO]? = nil
    ) {
        self.tag = tag
        self.version = version
        self.name = name
        self.notesMarkdown = notesMarkdown
        self.publishedAt = publishedAt
        self.url = url
        self.isLatest = isLatest
        self.assets = assets
    }
}

public struct RecompilationAssetDTO: Decodable, Sendable {
    public let name: String?
    public let os: String?

    public init(name: String? = nil, os: String? = nil) {
        self.name = name
        self.os = os
    }
}
