import Foundation
import HydraModel
import HydraNetwork
import Testing

@testable import HydraData

@Suite struct SupportMappingTests {
    @Test func regionsComeFromSonyAndPspSerials() {
        #expect(regionsOf(skus: ["SLUS-00001", "SCES 12345", "ULJS-00123", "NPJA00001", "junk"], platform: "Sony Playstation") == [.usa, .europe, .japan])
        #expect(regionsOf(skus: ["ULKS-00001", "UCAS-12345", "SLKA-1"], platform: nil) == [.korea, .asia])
        #expect(regionsOf(skus: [], platform: nil) == [])
    }

    @Test func dolphinIdsNeedAGameCubeOrWiiPlatform() {
        #expect(regionsOf(skus: ["GALE01", "GALP01", "GALJ01", "RSBK01"], platform: "Nintendo GameCube") == [.usa, .europe, .japan, .korea])
        #expect(regionsOf(skus: ["GALE01"], platform: "Nintendo 64") == [])
        #expect(regionsOf(skus: ["GALW01"], platform: "Nintendo Wii") == [.asia])
    }

    @Test func requirementsNeedAtLeastOneHtmlBlock() throws {
        func details(_ requirements: String) throws -> SteamAppDetailsDTO {
            try dto(#"{"name":"G","steam_appid":1,"pc_requirements":\#(requirements)}"#)
        }
        #expect(try details(#"{"minimum":"<ul>x</ul>","recommended":" "}"#).requirements() == SystemRequirements(minimumHtml: "<ul>x</ul>", recommendedHtml: nil))
        #expect(try details(#"{"minimum":""}"#).requirements() == nil)
        #expect(try details("[]").requirements() == nil)
    }

    @Test func friendSignalsReachEverySubscriber() async {
        let signals = FriendSignals()
        let first = signals.signals()
        let second = signals.signals()

        signals.emit(.presence(friendId: "u1", online: true))
        signals.emit(.requests)

        var firstIterator = first.makeAsyncIterator()
        var secondIterator = second.makeAsyncIterator()
        #expect(await firstIterator.next() == .presence(friendId: "u1", online: true))
        #expect(await firstIterator.next() == .requests)
        #expect(await secondIterator.next() == .presence(friendId: "u1", online: true))
    }

    @Test func signalsWithoutSubscribersAreDropped() async {
        let signals = FriendSignals()
        signals.emit(.gameSession)
        var iterator = signals.signals().makeAsyncIterator()
        signals.emit(.requests)
        #expect(await iterator.next() == .requests)
    }

    @Test func presignedUploadsPutUnsignedBytesAndFailOnErrors() async throws {
        let server = StubServer()
        server.on("/bucket/shot.png", method: "PUT", json: "")
        server.on("/bucket/denied.png", method: "PUT", status: 403, json: "<Error/>")

        try await server.client.putPresigned(url: "https://storage.example/bucket/shot.png?sig=1", bytes: Data([1, 2, 3]), mimeType: "image/png")
        let sent = try #require(server.requests.first)
        #expect(sent.method == "PUT")
        #expect(sent.host == "storage.example")
        #expect(sent.query("sig") == "1")
        #expect(sent.body == Data([1, 2, 3]))
        #expect(sent.headers["Content-Type"] == "image/png")
        #expect(sent.authorization == nil)

        await #expect(throws: APIError.self) {
            try await server.client.putPresigned(url: "https://storage.example/bucket/denied.png", bytes: Data(), mimeType: "image/png")
        }
    }
}
