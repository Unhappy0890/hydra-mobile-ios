import Foundation
import HydraModel
import HydraNetwork
import Testing

@testable import HydraData

@Suite struct CatalogueMappingTests {
    @Test func steamGameDetailsMergeAssetsAndStoreText() throws {
        let assets: ShopAssetsDTO = try dto(try fixtureText("assets"))
        let envelope: [String: SteamAppDetailsEnvelopeDTO] = try dto(try fixtureText("steam_appdetails"))
        let steam = try #require(envelope["1030300"]?.data)

        let game = detailedGame(shop: "steam", objectId: "1030300", assets: assets, steam: steam, locale: enUS)

        #expect(game.id == "steam:1030300")
        #expect(game.title == "Hollow Knight: Silksong")
        #expect(game.developer == "Team Cherry")
        #expect(game.releaseYear == 2025)
        #expect(game.heroUrl == assets.libraryHeroImageUrl)
        #expect(steam.controllerSupportLevel() == .full)
        #expect(!steam.toMedia().isEmpty)
        #expect(steam.toMedia().first?.type == .video)
        #expect(steam.toMedia().filter { $0.type == .screenshot }.count <= 8)
    }

    @Test func steamGameWithoutAssetsFallsBackToDerivedArtwork() {
        let game = detailedGame(shop: "steam", objectId: "5", assets: nil, steam: nil)

        #expect(game.title == "5")
        #expect(game.coverUrl == "https://shared.steamstatic.com/store_item_assets/steam/apps/5/library_600x900_2x.jpg")
        #expect(game.heroUrl == "https://shared.steamstatic.com/store_item_assets/steam/apps/5/library_hero.jpg")
    }

    @Test func classicsUseShopDetailsAndTheirCoverAsHero() throws {
        let classic: ShopDetailsDTO = try dto(try fixtureText("launchbox_shop_details"))
        let assets: ShopAssetsDTO = try dto(try fixtureText("launchbox_assets"))

        let game = detailedGame(shop: "launchbox", objectId: "2129", assets: assets, steam: nil, classic: classic, locale: enUS)

        #expect(game.id == "launchbox:2129")
        #expect(game.platform == classic.platform)
        #expect(game.heroUrl == (assets.libraryHeroImageUrl ?? game.coverUrl))
        #expect(classic.toMedia().count <= 8)
    }

    @Test func catalogueResultsMapToGames() throws {
        let page: CatalogueSearchResponseDTO = try dto(try fixtureText("search"))
        let games = (page.edges ?? []).map { $0.toGame() }

        #expect(!games.isEmpty)
        #expect(games.allSatisfy { !$0.coverUrl.isEmpty || $0.id.hasPrefix("epic") })
    }

    @Test func assetsMapDescriptionsToPlainText() throws {
        let game = try dto(ShopAssetsDTO.self, """
            {"objectId":"1","shop":"steam","title":"T","description":"A<br/>B &amp; C &#65;&#x42;<b>!</b>"}
            """).toGame()

        #expect(game.description == "A\nB & C AB!")
        #expect(game.genres == [])
        #expect(game.coverUrl.hasSuffix("/1/library_600x900_2x.jpg"))
    }

    @Test func plainTextHandlesEntitiesLikeKotlin() {
        // `&amp;` is decoded first, so a double-escaped entity ends up decoded once more.
        #expect(plainText("&amp;lt;p&amp;gt;") == "<p>")
        #expect(plainText("&#9999999999; &#xZZ; &nbsp;x ") == "&#9999999999; &#xZZ;  x")
        #expect(plainText("  <p>Hi</p>\n") == "Hi")
    }

    @Test func releaseDatesReadAsTheDeviceWritesThem() {
        #expect(displayDate("2005-10-18", locale: enUS) == "Oct 18, 2005")
        #expect(displayDate("Oct 18, 2005", locale: enUS) == "Oct 18, 2005")
        #expect(displayDate("2005-02-30", locale: enUS) == "2005-02-30")
        #expect(displayDate("2005-1-18", locale: enUS) == "2005-1-18")
    }

    @Test func searchResultsTakeTheFirstDeveloper() throws {
        let game = try dto(CatalogueSearchResultDTO.self, """
            {"objectId":"2","shop":"launchbox","title":"X","libraryImageUrl":"https://i/l.jpg","developers":["A","B"],
             "publishers":[],"platform":"N64","recompilations":[{"slug":"s"}]}
            """).toGame()

        #expect(game.developer == "A")
        #expect(game.publisher == nil)
        #expect(game.coverUrl == "https://i/l.jpg")
        #expect(game.heroUrl == "https://i/l.jpg")
        #expect(game.hasRecompilation)
    }

    @Test func languagesDropMarkupAndFlagFullAudio() throws {
        let details: SteamAppDetailsDTO = try dto("""
            {"name":"G","steam_appid":1,"supported_languages":"English<strong>*</strong>, French, German*, English<br><strong>*</strong>languages with full audio support"}
            """)

        #expect(details.languages() == [
            GameLanguage(name: "English", fullAudio: true),
            GameLanguage(name: "French", fullAudio: false),
            GameLanguage(name: "German", fullAudio: true),
        ])
    }

    @Test func controllerSupportFallsBackToCategories() throws {
        func details(_ extra: String) throws -> SteamAppDetailsDTO {
            try dto(#"{"name":"G","steam_appid":1\#(extra)}"#)
        }
        #expect(try details(#","controller_support":"partial","categories":[{"id":28}]"#).controllerSupportLevel() == .partial)
        #expect(try details(#","categories":[{"id":18},{"id":28}]"#).controllerSupportLevel() == .full)
        #expect(try details(#","categories":[{"id":18}]"#).controllerSupportLevel() == .partial)
        #expect(try details("").controllerSupportLevel() == nil)
    }

    @Test func steamMediaDropsMoviesWithoutAStreamAndKeepsTwo() throws {
        let details: SteamAppDetailsDTO = try dto("""
            {"name":"G","steam_appid":1,"movies":[
              {"id":1,"name":"a","thumbnail":"ta","mp4":{"480":"low","max":"max"}},
              {"id":2,"name":"b","thumbnail":"tb"},
              {"id":3,"name":"c","thumbnail":"tc","mp4":{"480":"low3"}},
              {"id":4,"name":"d","thumbnail":"td","hls_h264":"hls4"}],
             "screenshots":[{"id":1,"path_thumbnail":"s1t","path_full":"s1"}]}
            """)

        #expect(details.toMedia() == [
            GameMedia(type: .video, thumbnailUrl: "ta", fullUrl: "max", title: "a"),
            GameMedia(type: .video, thumbnailUrl: "tc", fullUrl: "low3", title: "c"),
            GameMedia(type: .screenshot, thumbnailUrl: "s1t", fullUrl: "s1", title: "Screenshot 1"),
        ])
    }

    @Test func protonDbRatingsParseLoosely() throws {
        let rating = try dto(ProtonDbDTO.self, #"{"tier":" Gold ","score":0.835,"total":12,"deckCompatibility":"VERIFIED"}"#).toModel()
        #expect(rating == ProtonDbRating(tier: .gold, scorePercent: 84, reports: 12, deck: .verified))
        #expect(try dto(ProtonDbDTO.self, "{}").toModel() == ProtonDbRating(tier: nil, scorePercent: nil, reports: nil, deck: .unknown))
    }

    @Test func statsKeepTheRatingOnlyWithReviews() throws {
        let stats = try dto(GameStatsDTO.self, #"{"playerCount":311,"averageScore":5,"reviewCount":611,"scoreDistribution":{"0":9,"1":3,"5":580,"6":1}}"#).toModel()
        #expect(stats == GameStats(activePlayers: 311, rating: 5, reviewCount: 611, scoreCounts: [1: 3, 5: 580]))
        #expect(try dto(GameStatsDTO.self, #"{"averageScore":4.5}"#).toModel() == GameStats(activePlayers: 0, rating: nil, reviewCount: 0))
    }

    @Test func howLongToBeatReadsHoursAndMinutes() throws {
        let entries: [HowLongToBeatDTO] = try dto(try fixtureText("hltb"))
        let models = entries.map { $0.toModel() }
        #expect(models.map(\.hours) == [28, 47.5, 65.5])
        #expect(models[1].durationLabel == "47½ hours")
        #expect(models[0].accuracyPercent == 100)

        let minutes = try dto(HowLongToBeatDTO.self, #"{"title":"Quick","duration":"35 Mins"}"#).toModel()
        #expect(minutes.hours.map { abs($0 - 0.5833) < 0.001 } == true)
        #expect(minutes.durationLabel == "35 mins")
        #expect(minutes.accuracyPercent == nil)
        #expect(try dto(HowLongToBeatDTO.self, #"{"title":"-","duration":"--"}"#).toModel().hours == nil)
    }

    @Test func achievementsKeepKotlinsDefaults() throws {
        let achievement = try dto(AchievementDTO.self, #"{"name":"A","displayName":"Alpha","set":{"id":4,"name":" "}}"#).toModel()
        #expect(achievement.id == "A")
        #expect(achievement.name == "Alpha")
        #expect(achievement.iconUrl == "")
        #expect(!achievement.hidden)
        #expect(achievement.set == AchievementSet(id: 4, name: nil, order: 0))
    }

    @Test func comparisonFillsGapsFromTheDefinitions() throws {
        let comparison: ComparedAchievementsDTO = try dto("""
            {"achievementsPointsTotal":100,
             "owner":{"totalAchievementCount":2,"unlockedAchievementCount":1,"achievementsPointsEarnedSum":10},
             "target":{"displayName":"Them","totalAchievementCount":2,"unlockedAchievementCount":2},
             "achievements":[
               {"displayName":"One","icon":"i1","ownerStat":{"unlocked":true,"unlockTime":5,"hardcoreUnlockTime":0},"targetStat":{"unlocked":true,"unlockTime":9}},
               {"displayName":"Two","icon":"i2","description":" ","targetStat":{"unlocked":false,"unlockTime":9}}]}
            """)
        let definitions = [
            Achievement(id: "a", name: "One", description: "d1", iconUrl: "i1", lockedIconUrl: nil, points: nil, rarityPercent: 3),
            Achievement(id: "b", name: "Two", description: "d2", iconUrl: "i2", lockedIconUrl: nil, points: nil, rarityPercent: 7),
        ]

        let model = comparison.toModel(definitions: definitions, ownerName: "Me", ownerAvatarUrl: nil)

        #expect(model.pointsTotal == 100)
        #expect(model.owner == ComparedPlayer(name: "Me", avatarUrl: nil, unlocked: 1, total: 2, points: 10))
        #expect(model.target == ComparedPlayer(name: "Them", avatarUrl: nil, unlocked: 2, total: 2, points: nil))
        #expect(model.achievements.map(\.key) == ["0-One", "1-Two"])
        #expect(model.achievements[0].description == "d1")
        #expect(model.achievements[0].rarityPercent == 3)
        #expect(model.achievements[0].mine == ComparedUnlock(unlocked: true, at: 5, hardcoreAt: nil))
        #expect(model.achievements[0].theirs == ComparedUnlock(unlocked: true, at: 9, hardcoreAt: nil))
        #expect(model.achievements[1].description == "d2")
        #expect(model.achievements[1].mine == nil)
        #expect(model.achievements[1].theirs == ComparedUnlock(unlocked: false, at: nil, hardcoreAt: nil))
    }

    @Test func comparisonWithoutOwnerStatsHasNoOwner() throws {
        let comparison: ComparedAchievementsDTO = try dto(#"{"achievements":[{"displayName":"X"}]}"#)
        let model = comparison.toModel(definitions: [], ownerName: "Me", ownerAvatarUrl: nil)
        #expect(model.owner == nil)
        #expect(model.target == ComparedPlayer(name: "", avatarUrl: nil, unlocked: 0, total: 0, points: nil))
        #expect(model.achievements.first?.theirs.unlocked == false)
    }

    @Test func steamLanguageNamesFollowTheLocale() {
        #expect(steamLanguage(locale: Locale(identifier: "pt_BR")) == "brazilian")
        #expect(steamLanguage(locale: Locale(identifier: "pt_PT")) == "portuguese")
        #expect(steamLanguage(locale: Locale(identifier: "es_ES")) == "spanish")
        #expect(steamLanguage(locale: Locale(identifier: "es_MX")) == "latam")
        #expect(steamLanguage(locale: Locale(identifier: "zh_TW")) == "tchinese")
        #expect(steamLanguage(locale: Locale(identifier: "zh_CN")) == "schinese")
        #expect(steamLanguage(locale: Locale(identifier: "ko_KR")) == "koreana")
        #expect(steamLanguage(locale: Locale(identifier: "sv_SE")) == "english")
    }

    @Test func instantsParseToMillisAndFailToZero() {
        #expect(parseInstant("2024-08-12T10:00:00.000Z") == 1_723_456_800_000)
        #expect(parseInstant("2024-08-12T10:00:00Z") == 1_723_456_800_000)
        #expect(parseInstant("nope") == 0)
        #expect(!deviceLanguage().isEmpty)
    }
}
