import Foundation

/// Steam store `appdetails` (anonymous), the desktop's source for Steam game details.
public struct SteamAppDetailsEnvelopeDTO: Decodable, Sendable {
    public let success: Bool?
    public let data: SteamAppDetailsDTO?

    public init(success: Bool? = nil, data: SteamAppDetailsDTO? = nil) {
        self.success = success
        self.data = data
    }
}

public struct SteamAppDetailsDTO: Decodable, Sendable {
    public let name: String
    public let steamAppId: Int64
    public let shortDescription: String?
    public let aboutTheGame: String?
    public let developers: [String]?
    public let publishers: [String]?
    public let genres: [SteamGenreDTO]?
    public let screenshots: [SteamScreenshotDTO]?
    public let movies: [SteamMovieDTO]?
    public let releaseDate: SteamReleaseDateDTO?
    /// Age ratings keyed by board ("pegi", "esrb", "usk"…), each `{rating, descriptors}`.
    /// Kept raw so an unexpected shape drops the ratings, not the whole details payload.
    public let ratings: JSONValue?
    public let controllerSupport: String?
    public let categories: [SteamCategoryDTO]?
    public let supportedLanguages: String?
    public let pcRequirements: JSONValue?
    public let contentDescriptors: SteamContentDescriptorsDTO?

    public init(
        name: String,
        steamAppId: Int64,
        shortDescription: String? = nil,
        aboutTheGame: String? = nil,
        developers: [String]? = nil,
        publishers: [String]? = nil,
        genres: [SteamGenreDTO]? = nil,
        screenshots: [SteamScreenshotDTO]? = nil,
        movies: [SteamMovieDTO]? = nil,
        releaseDate: SteamReleaseDateDTO? = nil,
        ratings: JSONValue? = nil,
        controllerSupport: String? = nil,
        categories: [SteamCategoryDTO]? = nil,
        supportedLanguages: String? = nil,
        pcRequirements: JSONValue? = nil,
        contentDescriptors: SteamContentDescriptorsDTO? = nil
    ) {
        self.name = name
        self.steamAppId = steamAppId
        self.shortDescription = shortDescription
        self.aboutTheGame = aboutTheGame
        self.developers = developers
        self.publishers = publishers
        self.genres = genres
        self.screenshots = screenshots
        self.movies = movies
        self.releaseDate = releaseDate
        self.ratings = ratings
        self.controllerSupport = controllerSupport
        self.categories = categories
        self.supportedLanguages = supportedLanguages
        self.pcRequirements = pcRequirements
        self.contentDescriptors = contentDescriptors
    }

    private enum CodingKeys: String, CodingKey {
        case name
        case steamAppId = "steam_appid"
        case shortDescription = "short_description"
        case aboutTheGame = "about_the_game"
        case developers
        case publishers
        case genres
        case screenshots
        case movies
        case releaseDate = "release_date"
        case ratings
        case controllerSupport = "controller_support"
        case categories
        case supportedLanguages = "supported_languages"
        case pcRequirements = "pc_requirements"
        case contentDescriptors = "content_descriptors"
    }
}

public struct SteamContentDescriptorsDTO: Decodable, Sendable {
    public let ids: [Int]?

    public init(ids: [Int]? = nil) {
        self.ids = ids
    }
}

public struct SteamCategoryDTO: Decodable, Sendable {
    public let id: Int

    public init(id: Int) {
        self.id = id
    }
}

public struct SteamGenreDTO: Decodable, Sendable {
    public let id: String?
    public let description: String

    public init(id: String? = nil, description: String) {
        self.id = id
        self.description = description
    }
}

public struct SteamScreenshotDTO: Decodable, Sendable {
    public let id: Int
    public let pathThumbnail: String
    public let pathFull: String

    public init(id: Int, pathThumbnail: String, pathFull: String) {
        self.id = id
        self.pathThumbnail = pathThumbnail
        self.pathFull = pathFull
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case pathThumbnail = "path_thumbnail"
        case pathFull = "path_full"
    }
}

public struct SteamMovieDTO: Decodable, Sendable {
    public let id: Int64
    public let name: String
    public let thumbnail: String
    public let mp4: SteamMovieSourcesDTO?
    public let hlsH264: String?

    public init(
        id: Int64,
        name: String,
        thumbnail: String,
        mp4: SteamMovieSourcesDTO? = nil,
        hlsH264: String? = nil
    ) {
        self.id = id
        self.name = name
        self.thumbnail = thumbnail
        self.mp4 = mp4
        self.hlsH264 = hlsH264
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case thumbnail
        case mp4
        case hlsH264 = "hls_h264"
    }
}

public struct SteamMovieSourcesDTO: Decodable, Sendable {
    public let low: String?
    public let max: String?

    public init(low: String? = nil, max: String? = nil) {
        self.low = low
        self.max = max
    }

    private enum CodingKeys: String, CodingKey {
        case low = "480"
        case max
    }
}

public struct SteamReleaseDateDTO: Decodable, Sendable {
    public let comingSoon: Bool?
    public let date: String?

    public init(comingSoon: Bool? = nil, date: String? = nil) {
        self.comingSoon = comingSoon
        self.date = date
    }

    private enum CodingKeys: String, CodingKey {
        case comingSoon = "coming_soon"
        case date
    }
}

public struct SteamGameAchievementsEnvelopeDTO: Decodable, Sendable {
    public let response: SteamGameAchievementsDTO?

    public init(response: SteamGameAchievementsDTO? = nil) {
        self.response = response
    }
}

public struct SteamGameAchievementsDTO: Decodable, Sendable {
    public let achievements: [SteamGameAchievementDTO]?

    public init(achievements: [SteamGameAchievementDTO]? = nil) {
        self.achievements = achievements
    }
}

public struct SteamGameAchievementDTO: Decodable, Sendable {
    public let internalName: String
    public let localizedDescription: String?

    public init(internalName: String, localizedDescription: String? = nil) {
        self.internalName = internalName
        self.localizedDescription = localizedDescription
    }

    private enum CodingKeys: String, CodingKey {
        case internalName = "internal_name"
        case localizedDescription = "localized_desc"
    }
}
