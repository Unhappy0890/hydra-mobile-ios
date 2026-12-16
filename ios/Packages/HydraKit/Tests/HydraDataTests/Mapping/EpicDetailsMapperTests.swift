import HydraModel
import HydraNetwork
import Testing

@testable import HydraData

/// `games/epic/{objectId}/shop-details` as the game page reads it.
@Suite struct EpicDetailsMapperTests {
    private func epic(shortDescription: String = "A survival horror sequel.") throws -> EpicShopDetailsDTO {
        try dto("""
            {"title":"Alan Wake 2","description":"<p>Saga Anderson arrives in <strong>Bright Falls</strong>.</p>",
             "shortDescription":"\(shortDescription)","developer":"Remedy Entertainment","publisher":"Epic Games Publishing",
             "genres":["Action","Horror"],"releaseDate":"2023-10-27T00:00:00.000Z","releaseYear":2023,"productSlug":"alan-wake-2",
             "screenshots":["https://img/1.jpg","https://img/2.jpg"],
             "videos":[{"id":"v1","title":"Launch Trailer","thumbnailUrl":"https://img/v1.jpg","url":"https://cdn/v1/manifest.m3u8","contentType":"application/x-mpegURL"},
                       {"id":"v2","title":null,"thumbnailUrl":null,"url":"https://cdn/v2/master.mpd","contentType":"application/dash+xml"}],
             "requirements":{"minimum":"GPU"},"supportedLanguages":["en"],"images":{"cover":"https://img/cover.jpg"},"assets":{}}
            """)
    }

    @Test func epicStorePageFillsTheGameText() throws {
        let game = detailedGame(shop: "epic", objectId: "ns:aw2", assets: nil, steam: nil, epic: try epic(), locale: enUS)

        #expect(game.id == "epic:ns:aw2")
        #expect(game.title == "Alan Wake 2")
        #expect(game.developer == "Remedy Entertainment")
        #expect(game.publisher == "Epic Games Publishing")
        #expect(game.genres == ["Action", "Horror"])
        // Epic's date-time is shown as a date in the device's style.
        #expect(game.releaseDate == "Oct 27, 2023")
        #expect(game.releaseYear == 2023)
        // The plain short description, like Steam's, before the long HTML one.
        #expect(game.description == "A survival horror sequel.")
    }

    @Test func longDescriptionStandsInAsPlainText() throws {
        let game = detailedGame(shop: "epic", objectId: "ns:aw2", assets: nil, steam: nil, epic: try epic(shortDescription: " "), locale: enUS)

        #expect(game.description == "Saga Anderson arrives in Bright Falls.")
    }

    @Test func playableTrailersComeFirstThenScreenshots() throws {
        let media = try epic().toMedia()

        // The DASH stream can't play here, so it's left out rather than shown as a dead button.
        #expect(media == [
            GameMedia(type: .video, thumbnailUrl: "https://img/v1.jpg", fullUrl: "https://cdn/v1/manifest.m3u8", title: "Launch Trailer"),
            GameMedia(type: .screenshot, thumbnailUrl: "https://img/1.jpg", fullUrl: "https://img/1.jpg", title: "Screenshot 1"),
            GameMedia(type: .screenshot, thumbnailUrl: "https://img/2.jpg", fullUrl: "https://img/2.jpg", title: "Screenshot 2"),
        ])
    }

    @Test func aTrailerWithoutAThumbnailBorrowsTheFirstScreenshot() throws {
        let page: EpicShopDetailsDTO = try dto("""
            {"screenshots":["https://img/1.jpg"],"videos":[{"url":"https://cdn/t.mp4?sig=1","contentType":null}]}
            """)

        #expect(page.toMedia().first == GameMedia(type: .video, thumbnailUrl: "https://img/1.jpg", fullUrl: "https://cdn/t.mp4?sig=1", title: "Trailer"))
    }
}
