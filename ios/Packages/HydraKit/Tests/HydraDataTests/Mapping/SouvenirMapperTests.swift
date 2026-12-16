import HydraModel
import HydraNetwork
import Testing

@testable import HydraData

@Suite struct SouvenirMapperTests {
    private func souvenir(achievements: String? = nil) throws -> SouvenirDTO {
        try dto("""
            {"id":"sv1","imageUrl":"https://example.com/shot.jpg","capturedAt":2000,"primaryAchievementName":"GODRICK",
             "achievements":\(achievements ?? """
                [{"name":"MARGIT","displayName":"Margit","description":"Defeated Margit","unlockTime":500},
                 {"name":"GODRICK","displayName":"Shardbearer Godrick","description":"Defeated Shardbearer Godrick",
                  "achievementIcon":"https://example.com/icon.jpg","unlockTime":1000}]
                """),
             "objectId":"1245620","shop":"steam","gameTitle":"Elden Ring"}
            """)
    }

    @Test func mapsThePrimaryAchievementDescriptionAndUnlockTime() throws {
        let souvenir = try #require(try souvenir().toModel())

        #expect(souvenir.achievementName == "Shardbearer Godrick")
        #expect(souvenir.achievementDescription == "Defeated Shardbearer Godrick")
        #expect(souvenir.unlockedAt == 1_000)
        #expect(souvenir.capturedAt == 2_000)
        #expect(souvenir.otherAchievements == 1)
    }

    @Test func blankDescriptionAndMissingUnlockTimeFallBack() throws {
        let souvenir = try #require(try souvenir(
            achievements: #"[{"name":"GODRICK","displayName":"Shardbearer Godrick","description":""}]"#
        ).toModel())

        #expect(souvenir.achievementDescription == nil)
        #expect(souvenir.unlockedAt == 2_000)
    }

    @Test func withoutAScreenshotOrGameThereIsNoSouvenir() throws {
        #expect(try dto(SouvenirDTO.self, #"{"objectId":"1"}"#).toModel() == nil)
        #expect(try dto(SouvenirDTO.self, #"{"imageUrl":"https://x/s.jpg"}"#).toModel() == nil)
    }

    @Test func idShopAndFlagsTakeKotlinsDefaults() throws {
        let souvenir = try #require(try dto(SouvenirDTO.self, """
            {"imageUrl":"https://x/s.jpg","objectId":"9","capturedAt":null,"gameContentDescriptorIds":[3],
             "gameIconUrl":"https://x/i.png","visibility":"FRIENDS",
             "achievements":[{"name":"A","displayName":"A","isRare":true,"isPlatinum":false}]}
            """).toModel())

        #expect(souvenir.id == "9-0")
        #expect(souvenir.game.id == "steam:9")
        #expect(souvenir.game.coverUrl == "https://shared.steamstatic.com/store_item_assets/steam/apps/9/library_600x900_2x.jpg")
        #expect(souvenir.achievementName == "A")
        #expect(souvenir.achievementIconUrl == "https://x/i.png")
        #expect(souvenir.isRare)
        #expect(!souvenir.isPlatinum)
        #expect(souvenir.isAdultOnly)
        #expect(souvenir.visibility == .friendsOnly)
    }
}
