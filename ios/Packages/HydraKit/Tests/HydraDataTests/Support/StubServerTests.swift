import Foundation
import HydraNetwork
import Testing

/// Smoke tests for the harness itself, and a worked example of using it.
@Suite struct StubServerTests {
    @Test func routesByMethodAndPathAndRecordsRequests() async throws {
        let server = StubServer()
        server.on("/features", json: #"["a","b"]"#)
        server.on("/catalogue/search", method: "POST") { request in
            .json(request.bodyText.contains("launchbox") ? #"{"edges":[],"count":1}"# : #"{"edges":[],"count":2}"#)
        }
        server.on(where: { $0.path.hasSuffix("/stats") }, json: #"{"playerCount":3}"#)

        #expect(try await server.api.features() == ["a", "b"])
        let status = try await server.client.exchange(HTTPRequest(.get, "games/steam/1/stats")).status
        #expect(status == 200)
        let search = try await server.client.send(try HTTPRequest.json(.post, "catalogue/search", body: ["shops": ["launchbox"]]))
        #expect(String(decoding: search, as: UTF8.self).contains("\"count\":1"))

        let posts = server.requests(method: "POST", path: "/catalogue/search")
        #expect(posts.count == 1)
        #expect(posts.first?.json["shops"] as? [String] == ["launchbox"])
        #expect(server.requests.map(\.path) == ["/features", "/games/steam/1/stats", "/catalogue/search"])
    }

    @Test func unmatchedRequestsAreNotFound() async throws {
        let server = StubServer()

        await #expect(throws: APIError.http(status: 404, body: Data(#"{"message":"not-found"}"#.utf8))) {
            try await server.client.send(HTTPRequest(.get, "nothing"))
        }
    }

    @Test func queryAndFixturesAreReadable() async throws {
        let server = StubServer()
        server.on("/catalogue/steam/genres") { request in
            .json(request.query("language") == "pt" ? #"["Ação"]"# : #"["Action"]"#)
        }
        server.on("/users/user0001", json: try fixtureText("user"))

        let genres: [String] = try await server.client.decode(HTTPRequest(.get, "catalogue/steam/genres", query: [URLQueryItem(name: "language", value: "pt")]))
        #expect(genres == ["Ação"])
        let user = try await server.client.send(HTTPRequest(.get, "users/user0001"))
        #expect(!user.isEmpty)
    }

    @Test func doublesAnswerLikeAndroidsTestDoubles() async throws {
        let library = EmptyLibrary()
        #expect(try await library.addToLibrary(game: .init(id: "steam:1", title: "G", coverUrl: "")))
        #expect(try await library.removeFromLibrary(gameId: "steam:1") == false)
        var games = library.games().makeAsyncIterator()
        #expect(await games.next() == [])
        let friends = FixedFriends()
        #expect(try await friends.cancelRequest(requestId: "r"))
        #expect(try await friends.acceptRequest(requestId: "r") == false)
    }
}
