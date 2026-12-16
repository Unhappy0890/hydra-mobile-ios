import Foundation
import Testing
@testable import HydraNetwork

/// Every response DTO is `Codable` so repositories can keep decoded responses in the offline store.
/// Encoding must be the inverse of decoding, most of all for the DTOs with a custom decoder.
@Suite struct DTORoundTripTests {
    private func roundTrip<T: Codable>(_ value: T) throws -> T {
        try HydraJSON.decoder().decode(T.self, from: HydraJSON.encoder().encode(value))
    }

    private func decode<T: Decodable>(_ json: String, as type: T.Type = T.self) throws -> T {
        try HydraJSON.decoder().decode(T.self, from: Data(json.utf8))
    }

    private func encodedText(_ value: some Encodable) throws -> String {
        String(decoding: try HydraJSON.encoder().encode(value), as: UTF8.self)
    }

    // MARK: Custom decoders

    @Test func gameStatsKeepTheScoreDistributionKeyedByStars() throws {
        let stats: GameStatsDTO = try decode("""
            {"playerCount":331,"averageScore":4.9,"reviewCount":756,
             "scoreDistribution":{"1":6,"2":1,"3":6,"4":27,"5":716}}
            """)
        // Not a flat `[1,6,2,1,...]` array, which is how Swift encodes an `[Int: Int]`.
        #expect(try encodedText(stats).contains(#""scoreDistribution":{"#))
        let again = try roundTrip(stats)
        #expect(again.scoreDistribution == [1: 6, 2: 1, 3: 6, 4: 27, 5: 716])
        #expect(again.playerCount == 331)
        #expect(again.averageScore == 4.9)
        #expect(again.reviewCount == 756)
        #expect(try encodedText(again) == encodedText(stats))
    }

    @Test func gameStatsWithoutABreakdownStayWithoutOne() throws {
        let stats: GameStatsDTO = try decode(#"{"playerCount":210,"averageScore":5,"reviewCount":660}"#)
        #expect(try encodedText(stats).contains("scoreDistribution") == false)
        let again = try roundTrip(stats)
        #expect(again.scoreDistribution == nil)
        #expect(again.averageScore == 5)
        let empty = try roundTrip(GameStatsDTO(scoreDistribution: [:]))
        #expect(empty.scoreDistribution == [:])
        #expect(try roundTrip(GameStatsDTO()).playerCount == nil)
    }

    @Test func authPayloadReadsLenientSecondsAndWritesPlainOnes() throws {
        for seconds in ["3600", "3600.0", #""3600""#] {
            let payload: AuthPayloadDTO = try decode(#"{"accessToken":"a","refreshToken":"r","expiresIn":\#(seconds)}"#)
            let again = try roundTrip(payload)
            #expect(again.accessToken == "a")
            #expect(again.refreshToken == "r")
            #expect(again.expiresIn == 3600)
        }
        let missing = try roundTrip(AuthPayloadDTO())
        #expect(missing.accessToken == nil && missing.refreshToken == nil && missing.expiresIn == nil)
    }

    @Test func refreshTokenResponseRoundTrips() throws {
        let response: RefreshTokenResponseDTO = try decode(#"{"accessToken":"a","expiresIn":"900"}"#)
        let again = try roundTrip(response)
        #expect(again.accessToken == "a")
        #expect(again.expiresIn == 900)
        #expect(try roundTrip(RefreshTokenResponseDTO()).expiresIn == nil)
    }

    @Test func jsonValueRoundTripsEveryCase() throws {
        let value: JSONValue = try decode("""
            {"n":null,"t":true,"f":false,"i":-7,"big":9007199254740993,"d":1.5,"s":"12",
             "empty":"","a":[1,"x",null,[true],{"k":2.25}],"o":{"nested":{"deep":[]}}}
            """)
        #expect(try roundTrip(value) == value)
        let object = try #require(value.objectValue)
        #expect(object["n"] == .null)
        #expect(object["big"] == .int(9_007_199_254_740_993))
        #expect(object["s"] == .string("12"))
        #expect(object["d"] == .double(1.5))
        #expect(try roundTrip(JSONValue.null) == .null)
        #expect(try roundTrip(JSONValue.array([])) == .array([]))
    }

    @Test func variantIdsKeepTheirNumberOrStringShape() throws {
        let manifest: SnapshotManifestDTO = try decode("""
            {"variants":[{"variantId":1},{"variantId":"abc","kind":"steam"}],
             "files":[{"variantId":1,"rawPath":"a","relativePath":"b","sizeBytes":3}]}
            """)
        let again = try roundTrip(manifest)
        #expect(again.variants?.map { $0.variantId } == [.int(1), .string("abc")])
        #expect(again.files?.first?.variantId == .int(1))
    }

    @Test func realtimeEnvelopeKeepsItsRawPayload() throws {
        let envelope: RealtimeEnvelopeDTO = try decode("""
            {"eventId":"e1","event":"chatTyping","payload":{"senderId":"abc","n":1.5,"ok":true,"gone":null}}
            """)
        let again = try roundTrip(envelope)
        #expect(again.payload == envelope.payload)
        #expect(again.payload?["gone"] == JSONValue.null)
    }

    // MARK: Sweep

    /// One decoder per fixture of `Fixtures/`; the check at the bottom fails when a fixture is added
    /// without an entry here.
    private static let decoders: [String: @Sendable (Data) throws -> any Encodable] = [
        "ach": { try HydraJSON.decoder().decode([AchievementDTO].self, from: $0) },
        "answers": { try HydraJSON.decoder().decode(ReviewAnswersResponseDTO.self, from: $0) },
        "friends": { try HydraJSON.decoder().decode(UserFriendsDTO.self, from: $0) },
        "library": { try HydraJSON.decoder().decode(UserLibraryDTO.self, from: $0) },
        "reviews": { try HydraJSON.decoder().decode(ReviewsResponseDTO.self, from: $0) },
        "search": { try HydraJSON.decoder().decode(CatalogueSearchResponseDTO.self, from: $0) },
        "similar": { try HydraJSON.decoder().decode([ShopAssetsDTO].self, from: $0) },
        "stats": { try HydraJSON.decoder().decode(UserStatsDTO.self, from: $0) },
        "steam_appdetails": { try HydraJSON.decoder().decode([String: SteamAppDetailsEnvelopeDTO].self, from: $0) },
        "ureviews": { try HydraJSON.decoder().decode(UserReviewsResponseDTO.self, from: $0) },
        "user": { try HydraJSON.decoder().decode(UserProfileDTO.self, from: $0) },
    ]

    /// The decoder for `name` run over `data`, then the same decoder over what it encoded.
    private func decodeEncodeDecode(_ name: String, _ data: Data) throws -> (first: Data, second: Data) {
        let decode = try #require(Self.decoders[name], "No decoder registered for fixture \(name)")
        let first = try HydraJSON.encoder().encode(AnyEncodable(try decode(data)))
        let second = try HydraJSON.encoder().encode(AnyEncodable(try decode(first)))
        return (first, second)
    }

    @Test(arguments: Self.decoders.keys.sorted())
    func fixtureSurvivesDecodeEncodeDecode(name: String) throws {
        let (first, second) = try decodeEncodeDecode(name, try fixture(name))
        #expect(first == second)
        // Nothing is invented on the way: whatever was written appears, unchanged, in the original.
        let original = try JSONSerialization.jsonObject(with: try fixture(name))
        let written = try JSONSerialization.jsonObject(with: first)
        #expect(Self.isSubset(written, of: original), "\(name): encoded JSON differs from the fixture")
    }

    @Test func everyFixtureHasADecoder() throws {
        let urls = try #require(Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: "Fixtures"))
        let names = Set(urls.map { $0.deletingPathExtension().lastPathComponent })
        #expect(names == Set(Self.decoders.keys))
    }

    /// `written` has no key or value that `original` lacks. Dropped keys (the DTOs ignore unknown ones) are fine.
    private static func isSubset(_ written: Any, of original: Any) -> Bool {
        switch (written, original) {
        case let (written as [String: Any], original as [String: Any]):
            written.allSatisfy { key, value in original[key].map { isSubset(value, of: $0) } ?? false }
        case let (written as [Any], original as [Any]):
            written.count == original.count && zip(written, original).allSatisfy { isSubset($0, of: $1) }
        case let (written as NSNumber, original as NSNumber):
            written == original
        case let (written as String, original as String):
            written == original
        default:
            false
        }
    }
}

private struct AnyEncodable: Encodable {
    let value: any Encodable
    init(_ value: any Encodable) { self.value = value }
    func encode(to encoder: any Encoder) throws { try value.encode(to: encoder) }
}
