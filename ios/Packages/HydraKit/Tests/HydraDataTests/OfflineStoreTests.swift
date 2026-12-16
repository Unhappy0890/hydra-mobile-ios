import Foundation
import HydraNetwork
import Synchronization
import Testing
@testable import HydraData

/// Port of Android's `OfflineStoreTest`.
@Suite struct OfflineStoreTests {
    private let root: URL
    private let browseDirectory: URL
    private let store: OfflineStore

    init() {
        root = FileManager.default.temporaryDirectory.appending(path: "offline-\(UUID().uuidString)", directoryHint: .isDirectory)
        browseDirectory = root.appending(path: "browse", directoryHint: .isDirectory)
        store = OfflineStore(
            accountDirectory: root.appending(path: "account", directoryHint: .isDirectory),
            browseDirectory: browseDirectory,
            maxBrowseBytes: 100
        )
    }

    @Test func offlineTheLastCopyStandsIn() async throws {
        _ = try await store.fetch(.account, key: "names") { ["Ana", "Eva"] }
        let fellBack = Mutex(false)

        let saved: [String] = try await store.fetch(.account, key: "names", onFallback: { fellBack.withLock { $0 = true } }) {
            throw APIError.offline
        }

        #expect(saved == ["Ana", "Eva"])
        #expect(fellBack.withLock { $0 })
    }

    @Test func offlineWithoutACopyStillFails() async {
        await #expect(throws: APIError.offline) {
            let _: [String] = try await store.fetch(.browse, key: "names") { throw APIError.offline }
        }
    }

    @Test func aSavedNilIsACopyToo() async throws {
        let first: [String]? = try await store.fetchOptional(.browse, key: "maybe") { nil }
        #expect(first == nil)

        // The API had nothing last time; offline, that is still the answer rather than a failure.
        let fellBack = Mutex(false)
        let saved: [String]? = try await store.fetchOptional(.browse, key: "maybe", onFallback: { fellBack.withLock { $0 = true } }) {
            throw APIError.offline
        }
        #expect(saved == nil)
        #expect(fellBack.withLock { $0 })

        _ = try await store.fetchOptional(.browse, key: "maybe") { ["Ana"] }
        let again: [String]? = try await store.fetchOptional(.browse, key: "maybe") { throw APIError.offline }
        #expect(again == ["Ana"])
    }

    @Test func optionalOfflineWithoutACopyStillFails() async {
        await #expect(throws: APIError.offline) {
            let _: [String]? = try await store.fetchOptional(.browse, key: "never") { throw APIError.offline }
        }
    }

    @Test func anHttpErrorIsNeverMaskedByTheCopy() async throws {
        _ = try await store.fetch(.browse, key: "names") { ["Ana"] }
        let gone = APIError.http(status: 404, body: Data())

        await #expect(throws: gone) {
            let _: [String] = try await store.fetch(.browse, key: "names") { throw gone }
        }
    }

    @Test func clearingForgetsEverythingAndDropsAnswersStillInFlight() async throws {
        await store.write(.account, key: "names", value: ["Ana"])
        await store.write(.browse, key: "names", value: ["Eva"])

        // Signing out while a request is out: its answer belongs to the old account.
        _ = try await store.fetch(.account, key: "late") { [store] in
            store.clear()
            return ["Old account"]
        }

        #expect(await store.read(.account, key: "names", as: [String].self) == nil)
        #expect(await store.read(.browse, key: "names", as: [String].self) == nil)
        #expect(await store.read(.account, key: "late", as: [String].self) == nil)
    }

    @Test func aCopyThatNoLongerDecodesIsDropped() async {
        await store.write(.account, key: "names", value: "not a list")

        #expect(await store.read(.account, key: "names", as: [String].self) == nil)
        #expect(await store.read(.account, key: "names", as: String.self) == nil)
    }

    @Test func browseCopiesAreTrimmedLeastRecentlyUsedFirst() async throws {
        try FileManager.default.createDirectory(at: browseDirectory, withIntermediateDirectories: true)
        let oldest = browseDirectory.appending(path: "oldest.json")
        try Data(String(repeating: "x", count: 70).utf8).write(to: oldest)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: oldest.path)
        let older = browseDirectory.appending(path: "older.json")
        try Data(String(repeating: "x", count: 30).utf8).write(to: older)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 2)], ofItemAtPath: older.path)

        await store.write(.browse, key: "new", value: ["Ana"])

        #expect(!FileManager.default.fileExists(atPath: oldest.path))
        #expect(FileManager.default.fileExists(atPath: older.path))
        #expect(await store.read(.browse, key: "new", as: [String].self) == ["Ana"])
    }

    @Test func keysWithSlashesAndSymbolsStayInTheirShelf() async throws {
        await store.write(.browse, key: "game/steam/../1030300:*", value: ["Hades"])

        #expect(await store.read(.browse, key: "game/steam/../1030300:*", as: [String].self) == ["Hades"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: browseDirectory.path).count == 1)
        #expect(OfflineStore.fileName("game/steam/../1030300:*") == "game%2Fsteam%2F..%2F1030300%3A%2A.json")
    }

    @Test func transportFailuresCountAsOfflineButCancellationDoesNot() {
        #expect(OfflineStore.isOffline(APIError.offline))
        #expect(OfflineStore.isOffline(APIError.transport(code: URLError.secureConnectionFailed.rawValue)))
        #expect(!OfflineStore.isOffline(APIError.decoding("bad")))
        #expect(!OfflineStore.isOffline(CancellationError()))
        #expect(!OfflineStore.isOffline(URLError(.cancelled)))
    }
}
