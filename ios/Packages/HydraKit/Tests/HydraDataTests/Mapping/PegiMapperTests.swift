import HydraModel
import HydraNetwork
import Testing

@testable import HydraData

@Suite struct PegiMapperTests {
    private func details(_ ratings: String) throws -> SteamAppDetailsDTO {
        try dto(#"{"name":"Elden Ring","steam_appid":1245620,"ratings":\#(ratings)}"#)
    }

    @Test func readsAgeAndDescriptors() throws {
        let details = try details(
            #"{"esrb":{"rating":"m"},"pegi":{"rating":"16","descriptors":"Violence\r\nIn-Game Purchases","use_age_gate":"true","required_age":"16"}}"#
        )

        #expect(details.pegiRating() == PegiRating(age: 16, descriptors: ["Violence", "In-Game Purchases"]))
        #expect(detailedGame(shop: "steam", objectId: "1245620", assets: nil, steam: details).pegi?.age == 16)
    }

    @Test func decodesEntitiesAndSkipsBlankDescriptors() throws {
        let details = try details(#"{"pegi":{"rating":"12","descriptors":"Bad Language &amp; Violence\r\n\r\n"}}"#)

        #expect(details.pegiRating()?.descriptors == ["Bad Language & Violence"])
    }

    @Test func noPegiEntryMeansNoRating() throws {
        // Silksong's shape: IARC-generated boards only.
        #expect(try details(#"{"dejus":{"rating_generated":"1","rating":"6"},"igrs":{"rating":"13"}}"#).pegiRating() == nil)
        #expect(try details("null").pegiRating() == nil)
    }

    @Test func unexpectedShapesAreIgnored() throws {
        #expect(try details("[]").pegiRating() == nil)
        #expect(try details(#"{"pegi":{"rating":"rp"}}"#).pegiRating() == nil)
        #expect(try details(#"{"pegi":{"rating":"15"}}"#).pegiRating() == nil)
        #expect(try details(#"{"pegi":"16"}"#).pegiRating() == nil)
    }
}
