import Foundation
import HydraModel

/// In-memory `ProfileRepository`. Profiles are looked up by id (`ProfileRepositoryConstants.selfId`
/// is you); unknown ids throw `NotFoundError`. Edits to your details, banner and souvenirs update
/// what `me()` and `profile(userId:)` emit.
public final class FakeProfileRepository: ProfileRepository {
    private let profiles: ValueBroadcast<[String: UserProfile]>
    private let libraries: [String: [LibraryGame]]
    private let ownId: String

    public static let sampleSouvenir = Souvenir(
        id: "sv-1", game: FakeData.summary(FakeData.hades), achievementName: "Escaped the Underworld",
        achievementDescription: "Beat Hades for the first time.", achievementIconUrl: FakeData.hades.coverUrl,
        screenshotUrl: FakeData.hades.heroUrl ?? FakeData.hades.coverUrl, likes: 5,
        capturedAt: FakeData.now - 5 * FakeData.day, unlockedAt: FakeData.now - 5 * FakeData.day
    )

    public init(
        me: UserSummary = FakeData.me,
        profiles: [UserProfile]? = nil,
        libraries: [String: [LibraryGame]] = [FakeData.me.id: FakeData.libraryGames]
    ) {
        ownId = me.id
        var all = profiles ?? FakeData.users.map { FakeData.profile(for: $0, relation: $0.id == FakeData.stranger.id ? .unrelated : .friends) }
        if !all.contains(where: { $0.user.id == me.id }) { all.append(FakeData.profile(for: me)) }
        if let index = all.firstIndex(where: { $0.user.id == me.id }), all[index].souvenirs.isEmpty {
            all[index].souvenirs = [Self.sampleSouvenir]
            all[index].souvenirsTotal = 1
        }
        self.profiles = ValueBroadcast(Dictionary(uniqueKeysWithValues: all.map { ($0.user.id, $0) }))
        self.libraries = libraries
    }

    public func me() -> AsyncStream<UserProfile> {
        let id = ownId
        return profiles.stream { $0[id] ?? FakeData.profile(for: FakeData.me) }
    }

    public func profile(userId: String) -> AsyncThrowingStream<UserProfile, any Error> {
        let id = resolve(userId)
        let source = profiles.stream { $0[id] }
        return AsyncThrowingStream { continuation in
            let task = Task {
                for await profile in source {
                    if let profile { continuation.yield(profile) } else {
                        continuation.finish(throwing: NotFoundError("User \(userId) not found"))
                        return
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func libraryPage(
        userId: String, sort: ProfileLibrarySort, platform: ProfileLibraryPlatform, skip: Int, take: Int
    ) async throws -> ProfileLibraryPage {
        guard profiles.value[resolve(userId)] != nil else { throw NotFoundError("User \(userId) not found") }
        var games = (libraries[resolve(userId)] ?? []).filter { game in
            switch platform {
            case .all: true
            case .pc: !game.isClassic
            case .classics: game.isClassic
            }
        }
        switch sort {
        case .playedRecently: games.sort { ($0.lastPlayedAt ?? 0) > ($1.lastPlayedAt ?? 0) }
        case .playtime: games.sort { $0.playtimeMinutes > $1.playtimeMinutes }
        case .achievements: games.sort { $0.achievementProgress > $1.achievementProgress }
        }
        let page = games.page(skip: skip, take: take)
        return ProfileLibraryPage(games: page.items, pinned: games.filter(\.isPinned), total: games.count, nextSkip: page.nextSkip)
    }

    public func souvenirPage(userId: String, sort: SouvenirSort, skip: Int, take: Int) async throws -> SouvenirPage {
        guard let profile = profiles.value[resolve(userId)] else { throw NotFoundError("User \(userId) not found") }
        var souvenirs = profile.souvenirs
        switch sort {
        case .recent: souvenirs.sort { $0.unlockedAt > $1.unlockedAt }
        case .oldest: souvenirs.sort { $0.unlockedAt < $1.unlockedAt }
        case .rarest: souvenirs.sort { ($0.isRare ? 1 : 0) > ($1.isRare ? 1 : 0) }
        }
        let page = souvenirs.page(skip: skip, take: take)
        return SouvenirPage(souvenirs: page.items, total: souvenirs.count, nextSkip: page.nextSkip)
    }

    public func friendPage(userId: String, skip: Int, take: Int) async throws -> FriendPage {
        guard let profile = profiles.value[resolve(userId)] else { throw NotFoundError("User \(userId) not found") }
        let page = profile.friends.page(skip: skip, take: take)
        return FriendPage(friends: page.items, total: profile.friends.count, nextSkip: page.nextSkip)
    }

    public func toggleSouvenirLike(ownerId: String, souvenirId: String) async throws -> Bool {
        updateSouvenir(ownerId: ownerId, souvenirId: souvenirId) { souvenir in
            souvenir.likedByMe.toggle()
            souvenir.likes += souvenir.likedByMe ? 1 : -1
        }
    }

    public func reportUser(userId: String, reason: ReportReason, description: String) async throws -> Bool {
        profiles.value[userId] != nil
    }

    public func reportSouvenir(ownerId: String, souvenirId: String, reason: ReportReason, description: String) async throws -> Bool {
        profiles.value[ownerId]?.souvenirs.contains { $0.id == souvenirId } == true
    }

    public func setSouvenirVisibility(souvenirId: String, visibility: ProfileVisibility) async throws -> Bool {
        updateSouvenir(ownerId: ownId, souvenirId: souvenirId) { $0.visibility = visibility }
    }

    public func deleteSouvenir(souvenirId: String) async throws -> Bool {
        guard profiles.value[ownId]?.souvenirs.contains(where: { $0.id == souvenirId }) == true else { return false }
        profiles.update { profiles in
            guard var profile = profiles[ownId] else { return }
            profile.souvenirs.removeAll { $0.id == souvenirId }
            profile.souvenirsTotal = profile.souvenirs.count
            profiles[ownId] = profile
        }
        return true
    }

    public func updateProfileDetails(displayName: String?, bio: String?) async throws -> ProfileEditResult {
        profiles.update { profiles in
            if let displayName { profiles[ownId]?.user.displayName = displayName }
            if let bio { profiles[ownId]?.bio = bio }
        }
        return .saved
    }

    public func uploadProfileImage(bytes: Data, mimeType: String) async throws -> ProfileEditResult {
        profiles.update { $0[ownId]?.user.avatarUrl = "https://cdn.hydralauncher.gg/avatars/\(ownId)" }
        return .saved
    }

    public func uploadBanner(bytes: Data, mimeType: String) async throws -> ProfileEditResult {
        profiles.update { $0[ownId]?.backgroundUrl = "https://cdn.hydralauncher.gg/banners/\(ownId)" }
        return .saved
    }

    public func removeBanner() async throws -> ProfileEditResult {
        profiles.update { $0[ownId]?.backgroundUrl = nil }
        return .saved
    }

    private func resolve(_ userId: String) -> String {
        userId == ProfileRepositoryConstants.selfId ? ownId : userId
    }

    private func updateSouvenir(ownerId: String, souvenirId: String, _ change: (inout Souvenir) -> Void) -> Bool {
        guard let index = profiles.value[ownerId]?.souvenirs.firstIndex(where: { $0.id == souvenirId }) else { return false }
        profiles.update { change(&$0[ownerId]!.souvenirs[index]) }
        return true
    }
}
