import Foundation
import HydraModel
import Security
import Synchronization
import Testing
@testable import HydraData

/// Port of Android's `SessionStoreTest`. The Keychain plays the cipher's part, so the "can't be
/// read right now" cases come from the storage instead.
@Suite struct SessionStoreTests {
    private let session = AuthSession(accessToken: "eyJ.access", refreshToken: "eyJ.refresh", expiresAtMillis: 42)

    /// Secure storage in memory; `failure` makes reads fail like a locked Keychain.
    private final class FakeStorage: SecureItemStorage {
        let blob: Mutex<Data?>
        let failure: (any Error & Sendable)?

        init(_ blob: Data? = nil, failure: (any Error & Sendable)? = nil) {
            self.blob = Mutex(blob)
            self.failure = failure
        }

        var stored: Data? { blob.withLock { $0 } }

        func load() throws -> Data? {
            if let failure { throw failure }
            return stored
        }

        func save(_ data: Data) throws { blob.withLock { $0 = data } }
        func delete() throws { blob.withLock { $0 = nil } }
    }

    /// A store on an install that has been launched before.
    private func store(_ storage: FakeStorage) -> SecureSessionStore {
        let preferences = InMemoryKeyValueStore()
        preferences.set(true, forKey: SecureSessionStore.installMarkerKey)
        return SecureSessionStore(storage: storage, preferences: preferences)
    }

    @Test func roundTrips() throws {
        let blob = try sealSession(session)
        #expect(openSession(blob) == .readable(session))

        let storage = FakeStorage()
        let store = store(storage)
        try store.write(session)
        #expect(store.read() == session)
        try store.clear()
        #expect(store.read() == nil)
    }

    @Test func dropsBlobsThatCanNeverBeRead() throws {
        #expect(openSession(Data("not json".utf8)) == .unreadable)
        #expect(openSession(Data(#"{"accessToken":"a"}"#.utf8)) == .unreadable)

        let storage = FakeStorage(Data("garbage".utf8))
        #expect(store(storage).read() == nil)
        #expect(storage.stored == nil)
    }

    @Test func keepsBlobsOnTransientKeychainErrors() throws {
        let blob = try sealSession(session)
        let storage = FakeStorage(blob, failure: KeychainItem.Failure(status: errSecInteractionNotAllowed))
        #expect(openSession(loading: storage) == .unavailable)
        #expect(store(storage).read() == nil)
        #expect(storage.stored == blob)
    }

    @Test func aSessionLeftByAnEarlierInstallIsDropped() throws {
        // The Keychain outlives the app, preferences don't: a fresh install starts signed out, as on Android.
        let storage = FakeStorage(try sealSession(session))
        let preferences = InMemoryKeyValueStore()
        let store = SecureSessionStore(storage: storage, preferences: preferences)

        #expect(store.read() == nil)
        #expect(storage.stored == nil)

        try store.write(session)
        #expect(SecureSessionStore(storage: storage, preferences: preferences).read() == session)
    }

    @Test func aFirstLaunchWithNothingStoredMarksTheInstall() {
        let preferences = InMemoryKeyValueStore()
        #expect(SecureSessionStore(storage: FakeStorage(), preferences: preferences).read() == nil)
        #expect(preferences.bool(forKey: SecureSessionStore.installMarkerKey) == true)
    }
}
