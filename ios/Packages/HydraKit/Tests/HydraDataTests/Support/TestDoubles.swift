import Foundation
import HydraData
import HydraModel

// Port of Android's `TestDoubles.kt`. See `StubServer.swift` for the HTTP harness.
//
// `testOfflineStore()` is not ported yet: `OfflineStore` belongs to the session/local data layer
// (HydraData/Local). Add it here when that lands.

/// A session that is always signed in or always signed out.
/// Add the `SessionRepository` members here as the protocol grows.
struct TestSession: SessionRepository {
    var signedIn: Bool
    init(signedIn: Bool) { self.signedIn = signedIn }
}

/// A device that is online, or not, until the test says otherwise.
struct TestNetwork: NetworkMonitor {
    var isOnline: Bool
    init(online: Bool = true) { isOnline = online }
}

/// A library with nothing in it where every edit is refused.
struct EmptyLibrary: LibraryRepository {
    func games() -> AsyncStream<[LibraryGame]> { .just([]) }
    func collections() -> AsyncStream<[GameCollection]> { .just([]) }
    func isInLibrary(gameId: String) -> AsyncStream<Bool> { .just(false) }
    func addToLibrary(game: Game) async throws -> Bool { true }
    func removeFromLibrary(gameId: String) async throws -> Bool { false }
    func toggleFavorite(gameId: String) async throws -> Bool { false }
    func createCollection(name: String) async throws -> CollectionResult { .failed }
    func renameCollection(collectionId: String, name: String) async throws -> CollectionResult { .failed }
    func deleteCollection(collectionId: String) async throws -> Bool { false }
    func setCollections(gameId: String, collectionIds: Set<String>) async throws -> Bool { false }
    func setCollectionOrder(collectionId: String, gameIds: [String]) async throws -> Bool { false }
    func setPinned(gameId: String, pinned: Bool) async throws -> Bool { false }
    func setHiddenFromOthers(gameId: String, hidden: Bool) async throws -> Bool { false }
    func moveToHiddenGames(gameId: String) async throws -> Bool { false }
    func hiddenGames() async throws -> [LibraryGame] { [] }
    func restoreFromHiddenGames(game: LibraryGame) async throws -> Bool { false }
    func updatePlaytime(gameId: String, hydraMinutes: Int) async throws -> Bool { false }
    func resetPlaytime(gameId: String) async throws -> Bool { false }
    func resetAchievements(gameId: String) async throws -> Bool { false }
    func artworkOptions(gameId: String, kind: ArtworkKind) async throws -> [ArtworkOption]? { nil }
    func setArtwork(gameId: String, kind: ArtworkKind, option: ArtworkOption) async throws -> Bool { false }
    func uploadArtwork(gameId: String, kind: ArtworkKind, bytes: Data, mimeType: String) async throws -> Bool { false }
    func resetArtwork(gameId: String, kind: ArtworkKind) async throws -> Bool { false }
    func sync() async throws -> Bool { false }
}

/// A fixed set of friends and requests where every action but `acceptRequest`, `refuseRequest`
/// and `findByFriendCode` succeeds, like Android's `FixedFriends`.
struct FixedFriends: FriendsRepository {
    var friendList: [Friend] = []
    var requestList: [FriendRequest] = []

    init(friends: [Friend] = [], requests: [FriendRequest] = []) {
        friendList = friends
        requestList = requests
    }

    func friends() -> AsyncStream<[Friend]> { .just(friendList) }
    func requests() -> AsyncStream<[FriendRequest]> { .just(requestList) }
    func refreshRequests() async throws {}
    func refresh() async throws {}
    func acceptRequest(requestId: String) async throws -> Bool { false }
    func refuseRequest(requestId: String) async throws -> Bool { false }
    func cancelRequest(requestId: String) async throws -> Bool { true }
    func findByFriendCode(code: String) async throws -> UserSummary? { nil }
    func sendRequest(userId: String) async throws -> Bool { true }
    func undoFriendship(userId: String) async throws -> Bool { true }
    func blockUser(userId: String) async throws -> Bool { true }
}

extension AsyncStream where Element: Sendable {
    /// A stream that yields `value` and never finishes, like a `StateFlow` that never changes.
    static func just(_ value: Element) -> AsyncStream<Element> {
        AsyncStream { continuation in continuation.yield(value) }
    }
}
