import Foundation
import Testing
@testable import HydraNetwork

/// Decodes anonymised responses captured from the production API.
@Suite struct DTODecodingTests {
    private func decode<T: Decodable>(_ type: T.Type = T.self, fixture name: String) throws -> T {
        try HydraJSON.decoder().decode(T.self, from: fixture(name))
    }

    private func decode<T: Decodable>(_ type: T.Type = T.self, json: String) throws -> T {
        try HydraJSON.decoder().decode(T.self, from: Data(json.utf8))
    }

    @Test func gameStatsWithAndWithoutTheScoreBreakdown() throws {
        let stats: GameStatsDTO = try decode(json: """
            {"playerCount":331,"downloadCount":660263,"averageScore":4.9,"reviewCount":756,
             "scoreDistribution":{"1":6,"2":1,"3":6,"4":27,"5":716}}
            """)
        #expect(stats.averageScore == 4.9)
        #expect(stats.scoreDistribution == [1: 6, 2: 1, 3: 6, 4: 27, 5: 716])

        // Stats the API cached before it sent the breakdown.
        let cached: GameStatsDTO = try decode(json: """
            {"playerCount":210,"downloadCount":334752,"averageScore":5,"reviewCount":660}
            """)
        #expect(cached.scoreDistribution == nil)
        #expect(cached.averageScore == 5)
    }

    @Test func reviews() throws {
        let dto: ReviewsResponseDTO = try decode(fixture: "reviews")
        let reviews = dto.reviews ?? []
        #expect((dto.totalCount ?? 0) > 0)
        #expect(reviews.allSatisfy { (1...5).contains($0.score) && !$0.user.displayName.trimmingCharacters(in: .whitespaces).isEmpty })
    }

    @Test func reviewAnswers() throws {
        // Shaped after the API's formatReviewAnswer, with the ids and names of reviews.json.
        let dto: ReviewAnswersResponseDTO = try decode(fixture: "answers")
        let answers = try #require(dto.answers)
        #expect(dto.totalCount == 3)
        #expect(answers.first?.detectedLanguage == "pt")
        #expect(answers.first?.hasUpvoted == true)
        #expect(answers[1].detectedLanguage == "")
        #expect(answers.last?.isBlocked == true)
    }

    @Test func catalogueSearch() throws {
        let dto: CatalogueSearchResponseDTO = try decode(fixture: "search")
        #expect((dto.count ?? 0) > 0)
        #expect(dto.edges?.first?.title == "Hollow Knight")
    }

    @Test func similarGames() throws {
        let dto: [ShopAssetsDTO] = try decode(fixture: "similar")
        #expect(!dto.isEmpty && dto.allSatisfy { $0.shop == "steam" })
    }

    @Test func achievements() throws {
        let dto: [AchievementDTO] = try decode(fixture: "ach")
        #expect(dto.count == 52)
        #expect(dto.first?.displayName == "Equipped")
    }

    @Test func userProfileStatsLibraryReviewsFriends() throws {
        let profile: UserProfileDTO = try decode(fixture: "user")
        #expect(profile.profileVisibility == "PUBLIC")
        #expect(profile.recentGames?.isEmpty == false)

        let stats: UserStatsDTO = try decode(fixture: "stats")
        #expect((stats.totalPlayTimeInSeconds?.value ?? 0) > 0)

        let library: UserLibraryDTO = try decode(fixture: "library")
        #expect((library.library?.first?.achievementCount ?? 0) > 0)

        let reviews: UserReviewsResponseDTO = try decode(fixture: "ureviews")
        #expect((reviews.reviews ?? []).allSatisfy { $0.game != nil })

        let friends: UserFriendsDTO = try decode(fixture: "friends")
        let list = friends.friends ?? []
        #expect(!list.isEmpty && list.count <= (friends.totalFriends ?? 0))
    }

    @Test func steamAppDetails() throws {
        let dto: [String: SteamAppDetailsEnvelopeDTO] = try decode(fixture: "steam_appdetails")
        let data = try #require(dto["1030300"]?.data)
        #expect(data.developers?.first == "Team Cherry")
        #expect(data.screenshots?.isEmpty == false && data.movies?.isEmpty == false)
    }

    // MARK: Beyond the Android tests: shapes the DTOs handle specially

    @Test func nullsDecodeLikeMissingKeys() throws {
        // Android coerces nulls to defaults; here the optionals are nil and mappers apply the defaults.
        let dto: ReviewsResponseDTO = try decode(json: #"{"reviews":null,"totalCount":null}"#)
        #expect(dto.reviews == nil && dto.totalCount == nil)
    }

    @Test func renamedKeysDecode() throws {
        let dto: SteamAppDetailsDTO = try decode(json: """
            {"name":"X","steam_appid":42,"short_description":"short","release_date":{"coming_soon":true,"date":"Soon"},
             "pc_requirements":[],"ratings":{"pegi":{"rating":"16"}},
             "movies":[{"id":1,"name":"t","thumbnail":"u","mp4":{"480":"low","max":"high"},"hls_h264":"hls"}]}
            """)
        #expect(dto.steamAppId == 42)
        #expect(dto.shortDescription == "short")
        #expect(dto.releaseDate?.comingSoon == true)
        #expect(dto.pcRequirements == .array([]))
        #expect(dto.ratings?.objectValue?["pegi"]?.objectValue?["rating"] == .string("16"))
        #expect(dto.movies?.first?.mp4?.low == "low")
        #expect(dto.movies?.first?.hlsH264 == "hls")
    }

    @Test func snapshotVariantIdsMayBeNumbersOrStrings() throws {
        let manifest: SnapshotManifestDTO = try decode(json: """
            {"variants":[{"variantId":1},{"variantId":"abc","kind":"steam"}],
             "files":[{"variantId":1,"rawPath":"a","relativePath":"b","sizeBytes":3}]}
            """)
        #expect(manifest.variants?.map { $0.variantId.content } == ["1", "abc"])
        #expect(manifest.files?.first?.variantId.content == "1")
    }

    @Test func realtimeEnvelopeKeepsItsPayloadRaw() throws {
        let envelope: RealtimeEnvelopeDTO = try decode(json: """
            {"eventId":"e1","event":"chatTyping","payload":{"senderId":"abc","n":1.5,"ok":true,"gone":null}}
            """)
        #expect(envelope.v == nil)
        #expect(envelope.payload?["senderId"] == .string("abc"))
        #expect(envelope.payload?["n"] == .double(1.5))
        #expect(envelope.payload?["ok"] == .bool(true))
        #expect(envelope.payload?["gone"] == JSONValue.null)
        let typing: ChatTypingEventDTO = try decode(json: #"{"senderId":"abc"}"#)
        #expect(typing.senderId == "abc")
    }

    @Test func catalogueFiltersKeepPlatformsRaw() throws {
        let dto: CatalogueFiltersDTO = try decode(json: """
            {"platforms":[{"key":"n64","name":"Nintendo 64"},"Sega Saturn"],"genres":["RPG"]}
            """)
        #expect(dto.platforms?.count == 2)
        #expect(dto.platforms?.first?.objectValue?["key"] == .string("n64"))
        #expect(dto.platforms?.last?.stringValue == "Sega Saturn")
    }

    @Test func requestBodiesOmitNilsAndKeepExplicitNulls() throws {
        let profile = UpdateProfileRequestDTO(displayName: "Neo", bio: nil)
        #expect(try encoded(profile) == #"{"displayName":"Neo"}"#)

        let update = UpdateScreenshotRequestDTO(isSpoiler: true, customGameTitle: .null)
        #expect(try encoded(update) == #"{"customGameTitle":null,"isSpoiler":true}"#)

        let body = HydraAPI.addGameBody(shop: "steam", objectId: "1")
        #expect(try encoded(body) == #"{"lastTimePlayed":null,"objectId":"1","playTimeInMilliseconds":0,"shop":"steam"}"#)
    }

    private func encoded(_ value: some Encodable) throws -> String {
        String(decoding: try HydraJSON.encoder().encode(value), as: UTF8.self)
    }
}
