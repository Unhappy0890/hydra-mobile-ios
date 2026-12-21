import Foundation
import HydraModel

/// Profiles. `me` is the signed-in user (a guest placeholder when signed out); `profile` reads
/// Hydra users, with `ProfileRepositoryConstants.selfId` for your own. Throws `NotFoundError` for unknown ids.
///
/// Port of Android's `ProfileRepository` in core/data/.../repository/Repositories.kt.
public protocol ProfileRepository: Sendable {
    /// Kotlin's `me: Flow`; never fails (signed out it's a guest placeholder).
    func me() -> AsyncStream<UserProfile>
    func profile(userId: String) -> AsyncThrowingStream<UserProfile, any Error>

    func badgeNames() async throws -> Set<String>?

    /// One page of `userId`'s library (a real id, not `selfId`), `skip` games in. The first page is
    /// kept for offline visits. Throws like `profile`. `take` defaults to `ProfileRepositoryConstants.libraryPageSize`.
    func libraryPage(
        userId: String,
        sort: ProfileLibrarySort,
        platform: ProfileLibraryPlatform,
        skip: Int,
        take: Int
    ) async throws -> ProfileLibraryPage

    /// One page of `userId`'s souvenirs; an empty page when the viewer can't see them. Throws like `profile`.
    /// `take` defaults to `ProfileRepositoryConstants.souvenirPageSize`.
    func souvenirPage(userId: String, sort: SouvenirSort, skip: Int, take: Int) async throws -> SouvenirPage

    /// One page of `userId`'s friends. Throws like `profile`. `take` defaults to `ProfileRepositoryConstants.friendPageSize`.
    func friendPage(userId: String, skip: Int, take: Int) async throws -> FriendPage

    /// Likes a souvenir of `ownerId`'s, or takes the like back; false when the API refused.
    func toggleSouvenirLike(ownerId: String, souvenirId: String) async throws -> Bool

    /// False when the report couldn't be sent.
    func reportUser(userId: String, reason: ReportReason, description: String) async throws -> Bool

    func reportSouvenir(ownerId: String, souvenirId: String, reason: ReportReason, description: String) async throws -> Bool

    func setSouvenirVisibility(souvenirId: String, visibility: ProfileVisibility) async throws -> Bool

    func deleteSouvenir(souvenirId: String) async throws -> Bool

    func updateProfileDetails(displayName: String?, bio: String?) async throws -> ProfileEditResult

    func uploadProfileImage(bytes: Data, mimeType: String) async throws -> ProfileEditResult

    func uploadBanner(bytes: Data, mimeType: String) async throws -> ProfileEditResult

    func removeBanner() async throws -> ProfileEditResult
}

/// Kotlin's `ProfileRepository.Companion`.
public enum ProfileRepositoryConstants {
    /// Kotlin's `SELF`: the id that stands for the signed-in user.
    public static let selfId = "me"
    public static let guestId = "guest"
    public static let placeholderIds: Set<String> = [selfId, guestId]
    public static let libraryPageSize = 12
    public static let souvenirPageSize = 24
    public static let friendPageSize = 20
}

public extension ProfileRepository {
    func libraryPage(
        userId: String,
        sort: ProfileLibrarySort,
        platform: ProfileLibraryPlatform,
        skip: Int
    ) async throws -> ProfileLibraryPage {
        try await libraryPage(
            userId: userId, sort: sort, platform: platform, skip: skip,
            take: ProfileRepositoryConstants.libraryPageSize
        )
    }

    func souvenirPage(userId: String, sort: SouvenirSort, skip: Int) async throws -> SouvenirPage {
        try await souvenirPage(
            userId: userId, sort: sort, skip: skip,
            take: ProfileRepositoryConstants.souvenirPageSize
        )
    }

    func friendPage(userId: String, skip: Int) async throws -> FriendPage {
        try await friendPage(userId: userId, skip: skip, take: ProfileRepositoryConstants.friendPageSize)
    }
}
