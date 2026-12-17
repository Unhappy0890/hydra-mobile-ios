import Foundation
import HydraModel
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

/// A catalogue repository on a `StubServer` with the answers of Android's `NetworkRepositoriesTest`
/// dispatcher (anonymised production responses). Signed out unless `session` says otherwise.
struct CatalogueHarness {
    let server: StubServer
    let offline: (store: OfflineStore, root: URL)
    let session: TestSession
    let account: AccountRepository

    init(
        server: StubServer = CatalogueHarness.productionServer(),
        offline: (store: OfflineStore, root: URL) = testOfflineStore(),
        session: TestSession = TestSession(signedIn: false)
    ) {
        self.server = server
        self.offline = offline
        self.session = session
        account = AccountRepository(api: server.api, session: session, offline: offline.store, network: TestNetwork())
    }

    /// The anonymised production answers of Android's `NetworkRepositoriesTest`.
    static func productionServer() -> StubServer {
        let server = StubServer()
        server.on("/catalogue/search", method: "POST") { request in
            .json(request.bodyText.contains("launchbox") ? (try? fixtureText("launchbox_search")) ?? "" : (try? fixtureText("search")) ?? "")
        }
        server.on("/catalogue/steam/genres") { request in
            .json(request.query("language") == "pt" ? #"["Ação","Estratégia","RPG"]"# : #"["Action","Strategy","RPG"]"#)
        }
        server.on("/catalogue/steam/tags", json: #"{"Atmospheric":4166,"Relaxing":1654}"#)
        server.on("/catalogue/steam/publishers", json: #"["Alice &amp; Smith","Team Cherry","Team Cherry"]"#)
        server.on(
            "/catalogue/filters",
            json: #"{"shop":"launchbox","platforms":[{"key":"n64","name":"Nintendo 64"},"Sega Saturn"],"genres":["Action"],"developers":[],"publishers":[]}"#
        )
        server.on("/games/launchbox/2129/assets", json: (try? fixtureText("launchbox_assets")) ?? "")
        server.on("/games/launchbox/2129/shop-details", json: (try? fixtureText("launchbox_shop_details")) ?? "")
        server.on("/api/appdetails", json: (try? fixtureText("steam_appdetails")) ?? "")
        server.on(where: { $0.path.hasSuffix("/1030300/assets") }, json: (try? fixtureText("assets")) ?? "")
        server.on(
            where: { $0.path.hasSuffix("/1030300/stats") },
            json: #"{"playerCount":311,"downloadCount":326569,"averageScore":5,"reviewCount":611,"scoreDistribution":{"1":3,"2":2,"3":6,"4":20,"5":580}}"#
        )
        server.on(where: { $0.path.hasSuffix("/how-long-to-beat") }, json: (try? fixtureText("hltb")) ?? "")
        server.on(where: { $0.path.hasSuffix("/achievements") }, json: (try? fixtureText("ach")) ?? "")
        server.on(where: { $0.path.hasSuffix("/1030300/reviews") }, json: (try? fixtureText("reviews")) ?? "")
        server.on(where: { $0.path.hasSuffix("/similar") }, json: (try? fixtureText("similar")) ?? "")
        return server
    }

    /// The device language, as Android's tests set `Locale.setDefault`.
    func repository(
        language: String = "en",
        steamMetadataLanguage: String? = nil,
        locale: Locale = Locale(identifier: "en-US"),
        library: any LibraryRepository = EmptyLibrary(),
        now: (@Sendable () -> Int64)? = nil
    ) -> NetworkCatalogueRepository {
        NetworkCatalogueRepository(
            api: server.api,
            steam: server.steam,
            steamWeb: SteamWebAPI(client: server.client),
            steam250: server.steam250,
            library: library,
            friends: FixedFriends(),
            account: account,
            offline: offline.store,
            language: language,
            steamMetadataLanguage: steamMetadataLanguage ?? NetworkCatalogueRepository.steamMetadataLanguage(for: language),
            locale: locale,
            now: now
        )
    }

    /// The same catalogue with every call failing, as when the device is offline.
    func offlineRepository(library: any LibraryRepository = EmptyLibrary()) -> NetworkCatalogueRepository {
        let client = unreachableClient()
        return NetworkCatalogueRepository(
            api: HydraAPI(client: client),
            steam: SteamStoreAPI(client: client),
            steamWeb: SteamWebAPI(client: client),
            steam250: Steam250API(client: client),
            library: library,
            friends: FixedFriends(),
            account: account,
            offline: offline.store,
            language: "en",
            steamMetadataLanguage: "en",
            locale: Locale(identifier: "en-US")
        )
    }
}

/// The first value of a stream (Kotlin's `Flow.first()`), which stops it.
func firstValue<S: AsyncSequence>(_ stream: S) async throws -> S.Element {
    for try await value in stream { return value }
    throw TimedOut()
}

/// The error `body` throws, or nil.
func thrownError(_ body: () async throws -> Void) async -> (any Error)? {
    do {
        try await body()
        return nil
    } catch {
        return error
    }
}

/// A flag a test flips while a stub handler reads it.
final class Switch: Sendable {
    private let state = Mutex(false)
    var isOn: Bool { state.withLock { $0 } }
    func turnOn() { state.withLock { $0 = true } }
}
