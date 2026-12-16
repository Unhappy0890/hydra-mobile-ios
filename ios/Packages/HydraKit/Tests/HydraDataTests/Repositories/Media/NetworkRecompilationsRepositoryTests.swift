import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

@Suite struct NetworkRecompilationsRepositoryTests {
    private let fixture = MediaFixture(features: [FeatureFlags.recompilations])

    private func repository() -> NetworkRecompilationsRepository {
        NetworkRecompilationsRepository(api: fixture.server.api, featureFlags: fixture.flags)
    }

    @Test func enabledFollowsTheFeatureFlag() async throws {
        let repository = repository()
        try await waitUntil { repository.currentEnabled }

        let off = MediaFixture(features: [FeatureFlags.screenshots])
        let other = NetworkRecompilationsRepository(api: off.server.api, featureFlags: off.flags)
        try await waitUntil { off.flags.currentEnabled == [FeatureFlags.screenshots] }
        #expect(!other.currentEnabled)
    }

    @Test func onlyLaunchboxGamesHaveRecompilations() async throws {
        let repository = repository()
        #expect(try await repository.forGame(gameId: "steam:10").isEmpty)
        #expect(try await repository.forGame(gameId: "launchbox:").isEmpty)
        #expect(fixture.server.requests(path: "/games/launchbox/10/recompilations").isEmpty)
    }

    @Test func forGameMapsTheSummariesAndTheTestedBadge() async throws {
        fixture.server.on("/games/launchbox/77/recompilations", json: #"""
        [{"slug":"port-a","name":"Port A","author":"jane","iconUrl":"https://i/a.png","version":"1.2",
          "tested":{"level":"gold","testedVersion":"1.1","features":[
            {"key":"launch","status":"works"},{"key":"cloudSaves","status":"testing"},
            {"key":"controllerBigPicture","status":"nope"},{"key":"unknown","status":"works"}]}},
         {"slug":"port-b","name":"  "}]
        """#)
        let list = try await repository().forGame(gameId: "launchbox:77")

        #expect(list.count == 2)
        let first = list[0]
        #expect(first.objectId == "77")
        #expect(first.name == "Port A")
        #expect(first.tested.level == .gold)
        #expect(first.tested.testedVersion == "1.1")
        #expect(first.tested.features == [
            TestedFeatureEntry(feature: .launch, status: .works),
            TestedFeatureEntry(feature: .cloudSaves, status: .testing),
            TestedFeatureEntry(feature: .controller, status: .unsupported),
        ])
        // A blank name falls back to the slug, and no badge means untested.
        #expect(list[1].name == "port-b")
        #expect(list[1].author == "")
        #expect(list[1].tested.level == .untested)
    }

    @Test func detailsFillTheSummaryAndDropEmptyFields() async throws {
        fixture.server.on("/games/launchbox/77/recompilations/port-a", json: #"""
        {"slug":"port-a","name":"Port A","author":"jane","repository":{"fullName":"jane/port-a","url":"https://github.com/jane/port-a"},
         "versionName":"v1","releasedAt":"2024-05-01T10:00:00Z","stars":42,"license":"  ","systems":["Win"],
         "romRequirement":"","game":{"title":"Doom","platform":"MS-DOS","libraryHeroImageUrl":"https://h/doom.jpg"},
         "reviewCount":3,"averageScore":4.5}
        """#)
        let details = try await repository().details(objectId: "77", slug: "port-a")

        #expect(details.summary.objectId == "77")
        #expect(details.repositoryName == "jane/port-a")
        #expect(details.repositoryUrl == "https://github.com/jane/port-a")
        #expect(details.releasedAt == 1_714_557_600_000)
        #expect(details.stars == 42)
        #expect(details.license == nil)
        #expect(details.romRequirement == nil)
        #expect(details.gameTitle == "Doom")
        #expect(details.heroUrl == "https://h/doom.jpg")
        #expect(details.reviewCount == 3)
        #expect(details.averageScore == 4.5)
    }

    @Test func onlyGithubRepositoryLinksAreKept() async throws {
        fixture.server.on("/games/launchbox/1/recompilations/x", json: #"""
        {"slug":"x","repository":{"fullName":"a/b","url":"https://evil.example/a/b"},"releasedAt":"garbage"}
        """#)
        let details = try await repository().details(objectId: "1", slug: "x")
        #expect(details.repositoryUrl == nil)
        // An unparsable date is 0, which is dropped.
        #expect(details.releasedAt == nil)
    }

    @Test func aMissingRecompilationIsNotFound() async throws {
        await #expect(throws: NotFoundError.self) {
            try await repository().details(objectId: "1", slug: "ghost")
        }
    }

    @Test func otherFailuresPassThroughDetails() async throws {
        fixture.server.on("/games/launchbox/1/recompilations/x", status: 500, json: "{}")
        await #expect(throws: APIError.self) {
            try await repository().details(objectId: "1", slug: "x")
        }
    }

    @Test func readmeSendsAtMostSixteenCharactersOfLanguage() async throws {
        fixture.server.on("/games/launchbox/1/recompilations/x/readme", json: #"{"markdown":"  ","translatedTo":"pt"}"#)
        let readme = try await repository().readme(objectId: "1", slug: "x", language: "pt-BR-and-a-very-long-tag")

        #expect(readme.markdown == nil)
        #expect(readme.translatedTo == "pt")
        #expect(fixture.server.requests(path: "/games/launchbox/1/recompilations/x/readme").first?.query("language") == "pt-BR-and-a-very")
    }

    @Test func releasesPickATitleAndCountAssets() async throws {
        fixture.server.on("/games/launchbox/1/recompilations/x/releases", json: #"""
        {"releases":[
          {"tag":"v2","name":"Second","notesMarkdown":"notes","publishedAt":"2024-05-01T10:00:00Z","isLatest":true,"assets":[{"name":"a"},{"name":"b"}]},
          {"tag":"v1","name":" ","version":"1.0","notesMarkdown":" "},
          {"tag":"v0"}]}
        """#)
        let releases = try await repository().releases(objectId: "1", slug: "x")

        #expect(releases.map(\.title) == ["Second", "1.0", "v0"])
        #expect(releases[0].isLatest)
        #expect(releases[0].assetCount == 2)
        #expect(releases[0].publishedAt == 1_714_557_600_000)
        #expect(releases[1].notesMarkdown == nil)
        #expect(releases[2].assetCount == 0)
    }

    @Test func launchboxObjectIdMatchesKotlin() {
        #expect(NetworkRecompilationsRepository.launchboxObjectId("launchbox:5:6") == "5:6")
        #expect(NetworkRecompilationsRepository.launchboxObjectId("steam:5") == nil)
        #expect(NetworkRecompilationsRepository.launchboxObjectId("launchbox: ") == nil)
        // substringAfter returns the whole string without a colon, as in Kotlin.
        #expect(NetworkRecompilationsRepository.launchboxObjectId("launchbox") == "launchbox")
    }
}
