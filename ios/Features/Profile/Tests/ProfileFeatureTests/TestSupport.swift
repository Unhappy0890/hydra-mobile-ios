import Foundation
import Synchronization
import HydraData
import HydraModel
@testable import ProfileFeature

/// Polls until `condition` holds, for at most two seconds.
@MainActor
func until(_ condition: @MainActor () -> Bool) async {
    for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
}

/// The fake profile repository, with failures switched on per call.
final class ScriptedProfileRepository: ProfileRepository {
    enum Failure: Hashable, Sendable {
        case souvenirPage, souvenirLike, library
    }

    let base: FakeProfileRepository
    private let failures = Mutex<Set<Failure>>([])
    private let profileFailures = Mutex(0)
    private let holdsProfile = Mutex(false)
    private let friendList: [Friend]?
    private let answersMe: Bool
    let friendPageCalls = Mutex(0)
    let profileCalls = Mutex(0)
    let libraryCalls = Mutex(0)

    /// `answersMe` false: `me()` never says who you are.
    init(base: FakeProfileRepository = FakeProfileRepository(), friends: [Friend]? = nil, answersMe: Bool = true) {
        self.base = base
        friendList = friends
        self.answersMe = answersMe
    }

    func fail(_ failure: Failure, _ on: Bool = true) {
        failures.withLock { if on { $0.insert(failure) } else { $0.remove(failure) } }
    }

    /// The next `count` profile loads fail with no connection.
    func failProfile(times count: Int) {
        profileFailures.withLock { $0 = count }
    }

    func holdProfile(_ hold: Bool) {
        holdsProfile.withLock { $0 = hold }
    }

    private func failing(_ failure: Failure) -> Bool {
        failures.withLock { $0.contains(failure) }
    }

    func me() -> AsyncStream<UserProfile> { answersMe ? base.me() : AsyncStream { _ in } }

    func badgeNames() async throws -> Set<String>? { try await base.badgeNames() }

    func profile(userId: String) -> AsyncThrowingStream<UserProfile, any Error> {
        profileCalls.withLock { $0 += 1 }
        let fails = profileFailures.withLock { count in
            defer { count = max(count - 1, 0) }
            return count > 0
        }
        if fails { return AsyncThrowingStream { $0.finish(throwing: URLError(.notConnectedToInternet)) } }
        if holdsProfile.withLock({ $0 }) { return AsyncThrowingStream { _ in } }
        return base.profile(userId: userId)
    }

    func libraryPage(userId: String, sort: ProfileLibrarySort, platform: ProfileLibraryPlatform, skip: Int, take: Int) async throws -> ProfileLibraryPage {
        libraryCalls.withLock { $0 += 1 }
        if failing(.library) { throw URLError(.notConnectedToInternet) }
        return try await base.libraryPage(userId: userId, sort: sort, platform: platform, skip: skip, take: take)
    }

    func souvenirPage(userId: String, sort: SouvenirSort, skip: Int, take: Int) async throws -> SouvenirPage {
        if failing(.souvenirPage) { throw URLError(.notConnectedToInternet) }
        return try await base.souvenirPage(userId: userId, sort: sort, skip: skip, take: take)
    }

    func friendPage(userId: String, skip: Int, take: Int) async throws -> FriendPage {
        friendPageCalls.withLock { $0 += 1 }
        guard let friendList else { return try await base.friendPage(userId: userId, skip: skip, take: take) }
        let end = min(skip + take, friendList.count)
        return FriendPage(friends: Array(friendList[min(skip, end)..<end]), total: friendList.count, nextSkip: end < friendList.count ? end : nil)
    }

    func toggleSouvenirLike(ownerId: String, souvenirId: String) async throws -> Bool {
        if failing(.souvenirLike) { return false }
        return try await base.toggleSouvenirLike(ownerId: ownerId, souvenirId: souvenirId)
    }

    func reportUser(userId: String, reason: ReportReason, description: String) async throws -> Bool {
        try await base.reportUser(userId: userId, reason: reason, description: description)
    }

    func reportSouvenir(ownerId: String, souvenirId: String, reason: ReportReason, description: String) async throws -> Bool {
        try await base.reportSouvenir(ownerId: ownerId, souvenirId: souvenirId, reason: reason, description: description)
    }

    func setSouvenirVisibility(souvenirId: String, visibility: ProfileVisibility) async throws -> Bool {
        try await base.setSouvenirVisibility(souvenirId: souvenirId, visibility: visibility)
    }

    func deleteSouvenir(souvenirId: String) async throws -> Bool {
        try await base.deleteSouvenir(souvenirId: souvenirId)
    }

    func updateProfileDetails(displayName: String?, bio: String?) async throws -> ProfileEditResult {
        try await base.updateProfileDetails(displayName: displayName, bio: bio)
    }

    func uploadProfileImage(bytes: Data, mimeType: String) async throws -> ProfileEditResult {
        try await base.uploadProfileImage(bytes: bytes, mimeType: mimeType)
    }

    func uploadBanner(bytes: Data, mimeType: String) async throws -> ProfileEditResult {
        try await base.uploadBanner(bytes: bytes, mimeType: mimeType)
    }

    func removeBanner() async throws -> ProfileEditResult {
        try await base.removeBanner()
    }
}

/// A friend for list tests: `index` names them.
func sampleFriend(_ index: Int) -> Friend {
    Friend(user: UserSummary(id: "u-\(index)", displayName: "Player \(index)", avatarUrl: nil, isCloudSubscriber: false), presence: .offline, currentGame: nil)
}
