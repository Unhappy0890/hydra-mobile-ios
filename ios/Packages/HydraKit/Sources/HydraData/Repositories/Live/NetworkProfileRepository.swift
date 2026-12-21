import Foundation
import HydraModel
import HydraNetwork
import Synchronization

/// Profiles from the Hydra API. Requests carry your session, so profiles shared with friends open
/// once you're friends, and your own shows everything. Signed out, `me` is a guest placeholder.
///
/// `uploadClient` carries no Hydra credentials: images go straight to a presigned url.
///
/// Port of Android's `NetworkProfileRepository`. `language` stands in for `Locale.getDefault().language`.
public final class NetworkProfileRepository: ProfileRepository {
    private let api: HydraAPI
    private let account: AccountRepository
    private let friends: any FriendsRepository
    private let session: any SessionRepository
    private let offline: OfflineStore
    private let uploadClient: HTTPClient
    private let language: @Sendable () -> String

    /// The badge catalogue rarely changes, so it's fetched once per locale.
    private let cachedBadges = Mutex<(locale: String, entries: [String: BadgeDTO])?>(nil)

    public init(
        api: HydraAPI,
        account: AccountRepository,
        friends: any FriendsRepository,
        session: any SessionRepository,
        offline: OfflineStore,
        uploadClient: HTTPClient,
        language: @escaping @Sendable () -> String = { DeviceLocale.current.language.languageCode?.identifier ?? "" }
    ) {
        self.api = api
        self.account = account
        self.friends = friends
        self.session = session
        self.offline = offline
        self.uploadClient = uploadClient
        self.language = language
    }

    public func me() -> AsyncStream<UserProfile> {
        StreamCombiner.latest(session.signedIn, account.me, friends.friends()) { signedIn, me, friendList in
            if let me {
                return Self.ownProfile(of: me, friendCount: friendList.count)
            } else if signedIn {
                // Signed in, but /profile/me hasn't answered yet.
                return Self.placeholder(UserSummary(id: ProfileRepositoryConstants.selfId, displayName: "", avatarUrl: nil, isCloudSubscriber: false))
            } else {
                return Self.placeholder(Self.guest)
            }
        }
    }

    public func profile(userId: String) -> AsyncThrowingStream<UserProfile, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let me = try await account.current()
                    if userId == ProfileRepositoryConstants.selfId || userId == me?.id {
                        continuation.yield(try await ownProfile(me))
                    } else {
                        for try await profile in otherProfile(userId: userId, signedIn: me != nil) {
                            continuation.yield(profile)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func badgeNames() async throws -> Set<String>? {
        guard let me = try await account.current() else { return nil }
        let api = api
        let profile = try await attempt {
            try await part(me.id, "profile", as: UserProfileDTO.self) { try await api.user(userId: me.id) }
        }
        return profile.map { Set($0.badges ?? []) }
    }

    private func ownProfile(_ me: MeDTO?) async throws -> UserProfile {
        guard let me else {
            if session.currentSignedIn { throw APIError.offline }
            return Self.placeholder(Self.guest)
        }
        return try await fetchProfile(userId: me.id, me: me)
    }

    /// The relation follows your friend lists, so accepting or cancelling shows at once.
    private func otherProfile(userId: String, signedIn: Bool) -> AsyncThrowingStream<UserProfile, any Error> {
        AsyncThrowingStream { continuation in
            struct Latest {
                var profile: UserProfile?
                var friends: [Friend]?
                var requests: [FriendRequest]?

                func relation(of userId: String, signedIn: Bool) -> UserProfile? {
                    guard var profile, let friends, let requests else { return nil }
                    let request = requests.first { $0.user.id == userId }
                    profile.relation = if !signedIn {
                        .unknown
                    } else if friends.contains(where: { $0.user.id == userId }) {
                        .friends
                    } else if request?.direction == .sent {
                        .requestSent
                    } else if request?.direction == .received {
                        .requestReceived
                    } else {
                        .unrelated
                    }
                    return profile
                }
            }
            let latest = Mutex(Latest())
            let friendsStream = friends.friends()
            let requestsStream = friends.requests()
            let tasks = [
                Task {
                    do {
                        let profile = try await fetchProfile(userId: userId, me: nil)
                        latest.withLock { state in
                            state.profile = profile
                            if let value = state.relation(of: userId, signedIn: signedIn) { continuation.yield(value) }
                        }
                    } catch {
                        continuation.finish(throwing: error)
                    }
                },
                Task {
                    for await list in friendsStream {
                        latest.withLock { state in
                            state.friends = list
                            if let value = state.relation(of: userId, signedIn: signedIn) { continuation.yield(value) }
                        }
                    }
                },
                Task {
                    for await list in requestsStream {
                        latest.withLock { state in
                            state.requests = list
                            if let value = state.relation(of: userId, signedIn: signedIn) { continuation.yield(value) }
                        }
                    }
                },
            ]
            continuation.onTermination = { _ in tasks.forEach { $0.cancel() } }
        }
    }

    /// One request of the profile; offline, the copy saved on the last visit stands in.
    private func part<T: Codable & Sendable>(
        _ userId: String,
        _ name: String,
        as type: T.Type = T.self,
        request: @Sendable () async throws -> T
    ) async throws -> T {
        try await offline.fetch(.browse, key: "user/\(userId)/\(name)", as: T.self, request: request)
    }

    private func fetchProfile(userId: String, me: MeDTO?) async throws -> UserProfile {
        let api = api

        let user: UserProfileDTO
        do {
            user = try await part(userId, "profile") {
                try await api.user(userId: userId)
            }
        } catch {
            if (error as? APIError)?.isNotFound == true { throw NotFoundError("Unknown user \(userId)") }
            throw error
        }
        let isPrivate = if me != nil {
            false
        } else if user.profileVisibility == "PRIVATE" {
            true
        } else if user.profileVisibility == "FRIENDS" {
            user.relation?.status != "ACCEPTED"
        } else {
            false
        }
        async let statsResult: UserStatsDTO? = isPrivate ? nil : try await attempt {
            try await part(userId, "stats", as: UserStatsDTO.self) {
                try await api.userStats(userId: userId)
            }
        }
        async let reviewsResult: UserReviewsResponseDTO? = isPrivate ? nil : try await attempt {
            try await part(userId, "reviews", as: UserReviewsResponseDTO.self) {
                try await api.userReviews(userId: userId)
            }
        }
        async let souvenirsResult: SouvenirPage? = isPrivate ? nil : try await attempt {
            try await souvenirs(userId: userId, sort: .recent, skip: 0, take: ProfileRepositoryConstants.souvenirPageSize)
        }
        // Badges show even on private profiles, like desktop.
        async let catalogueResult: [String: BadgeDTO]? = (user.badges ?? []).isEmpty ? nil : try await attempt {
            try await badgeCatalogue(language())
        }

        let currentGame = user.currentGame?.toModel()
        let summary = me?.toSummary()
            ?? UserSummary(id: user.id, displayName: user.displayName, avatarUrl: user.profileImageUrl, isCloudSubscriber: user.hasActiveSubscription ?? false)
        let stats = try await statsResult
        let reviews = try await reviewsResult
        let souvenirs = try await souvenirsResult
        let catalogue = try await catalogueResult
        let friendList = user.friends ?? []
        return UserProfile(
            user: summary,
            backgroundUrl: user.backgroundImageUrl,
            friendCode: me?.id,
            presence: currentGame != nil ? .inGame : (me != nil ? .online : .unknown),
            currentGame: currentGame,
            stats: ProfileStats(
                games: stats?.libraryCount ?? 0,
                playtimeHours: Int((stats?.totalPlayTimeInSeconds?.value ?? 0) / 3600),
                friends: stats?.friendsCount ?? user.totalFriends ?? friendList.count,
                playtimeTopPercent: stats?.totalPlayTimeInSeconds?.topPercentile,
                achievementsUnlocked: stats?.unlockedAchievementSum,
                points: stats?.achievementsPointsEarnedSum?.value,
                pointsTopPercent: stats?.achievementsPointsEarnedSum?.topPercentile,
                karma: user.karma
            ),
            relation: me != nil ? .myself : .unknown,
            recentGames: (user.recentGames ?? []).map { $0.toRecentGame(playingNowId: currentGame?.game.id) },
            reviews: (reviews?.reviews ?? []).map { $0.toModel(fallbackGame: nil, meId: me?.id) },
            souvenirs: souvenirs?.souvenirs ?? [],
            bio: user.bio ?? "",
            isPrivate: isPrivate,
            badges: catalogue.map { user.toBadges(catalogue: $0) } ?? [],
            friends: isPrivate ? [] : friendList.map(Self.toProfileFriend),
            souvenirsTotal: souvenirs?.total ?? 0,
            souvenirsHidden: souvenirs?.hidden,
            souvenirsLimitReached: souvenirs?.limitReached == true
        )
    }

    public func libraryPage(
        userId: String,
        sort: ProfileLibrarySort,
        platform: ProfileLibraryPlatform,
        skip: Int,
        take: Int
    ) async throws -> ProfileLibraryPage {
        // The API rejects pages smaller than five.
        let size = max(take, 5)
        // The desktop's shop sets for each filter.
        let shops = switch platform {
        case .all: HydraAPI.defaultShops
        case .pc: ["steam", LibraryGame.epicShop]
        case .classics: [LibraryGame.classicsShop]
        }
        let api = api
        let request: @Sendable () async throws -> UserLibraryDTO = {
            try await api.userLibrary(userId: userId, take: size, skip: skip, sortBy: sort.apiValue, shops: shops)
        }
        // Only the first page is kept; offline, the rest of the library just doesn't load.
        let page: UserLibraryDTO
        if skip == 0 {
            page = try await offline.fetch(
                .browse,
                key: "user/\(userId)/library-\(sort.apiValue)-\(platform.kotlinName)",
                as: UserLibraryDTO.self,
                request: request
            )
        } else {
            page = try await request()
        }
        let library = page.library ?? []
        let next = skip + library.count
        let total = page.totalCount
        return ProfileLibraryPage(
            games: library.map { $0.toLibraryGame() },
            pinned: (page.pinnedGames ?? []).map { $0.toLibraryGame() },
            total: total,
            nextSkip: library.count >= size && (total == nil || next < total!) ? next : nil
        )
    }

    public func souvenirPage(userId: String, sort: SouvenirSort, skip: Int, take: Int) async throws -> SouvenirPage {
        try await souvenirs(userId: userId, sort: sort, skip: skip, take: take)
    }

    /// The API answers with an empty body when the viewer can't see the souvenirs.
    private func souvenirs(userId: String, sort: SouvenirSort, skip: Int, take: Int) async throws -> SouvenirPage {
        let language = language()
        let api = api
        let request: @Sendable () async throws -> SouvenirsResponseDTO? = {
            try Self.decodeSouvenirs(try await api.userSouvenirs(userId: userId, take: take, skip: skip, sortBy: sort.apiValue, language: language))
        }
        let response: SouvenirsResponseDTO?
        if skip == 0 {
            response = try await offline.fetchOptional(.browse, key: "user/\(userId)/souvenirs-\(sort.apiValue)-\(language)", request: request)
        } else {
            response = try await request()
        }
        let items = response?.items ?? []
        let total = response?.total ?? 0
        let next = skip + items.count
        let hidden: SouvenirsHidden? = switch response?.hiddenReason {
        case "FRIENDS_ONLY": .friendsOnly
        case "PRIVATE": .private
        default: nil
        }
        return SouvenirPage(
            souvenirs: items.compactMap { $0.toModel() },
            total: max(total, next),
            nextSkip: items.count >= take && next < total ? next : nil,
            hidden: hidden,
            limitReached: response?.hasReachedLimit == true
        )
    }

    public func friendPage(userId: String, skip: Int, take: Int) async throws -> FriendPage {
        let size = max(take, 5)
        let page = try await api.userFriends(userId: userId, take: size, skip: skip)
        let list = page.friends ?? []
        let totalFriends = page.totalFriends ?? 0
        let next = skip + list.count
        return FriendPage(
            friends: list.map(Self.toProfileFriend),
            total: max(totalFriends, next),
            nextSkip: list.count >= size && next < totalFriends ? next : nil
        )
    }

    public func toggleSouvenirLike(ownerId: String, souvenirId: String) async throws -> Bool {
        try await attempt { try await api.likeSouvenir(userId: ownerId, souvenirId: souvenirId) } != nil
    }

    public func setSouvenirVisibility(souvenirId: String, visibility: ProfileVisibility) async throws -> Bool {
        try await attempt {
            try await api.setSouvenirVisibility(souvenirId: souvenirId, request: SouvenirVisibilityRequestDTO(visibility: visibility.apiValue))
        } != nil
    }

    public func deleteSouvenir(souvenirId: String) async throws -> Bool {
        try await attempt { try await api.deleteSouvenir(souvenirId: souvenirId) } != nil
    }

    public func updateProfileDetails(displayName: String?, bio: String?) async throws -> ProfileEditResult {
        let name = displayName?.trimmed
        let about = bio?.trimmed
        if name == nil && about == nil { return .saved }
        if let name, !Self.displayNameLength.contains(name.utf16.count) { return .failed }
        if let about, about.utf16.count > ProfileTextLimits.bioLength { return .failed }
        if try await attempt({ try await api.updateProfile(request: UpdateProfileRequestDTO(displayName: name, bio: about)) }) == nil {
            return .failed
        }
        account.update { $0.editing(displayName: name, bio: about.map { .some($0) }) }
        return .saved
    }

    public func uploadProfileImage(bytes: Data, mimeType: String) async throws -> ProfileEditResult {
        guard let fileExtension = Self.imageExtension(mimeType) else { return .unsupported }
        if bytes.count > ProfileImageLimits.avatarBytes { return .tooLarge }
        let result = try await attemptResult { [api, uploadClient] in
            let upload = try await api.profileImageUploadUrl(request: ImageUploadRequestDTO(imageExt: fileExtension, imageLength: Int64(bytes.count)))
            try await uploadClient.putPresigned(url: upload.presignedUrl, bytes: bytes, mimeType: "image/\(fileExtension)")
            try await api.updateProfile(request: UpdateProfileRequestDTO(profileImageUrl: upload.profileImageUrl))
            return upload.profileImageUrl
        }
        guard case let .success(url) = result else { return .failed }
        account.update { $0.editing(profileImageUrl: .some(url)) }
        try await account.refresh()
        return .saved
    }

    public func uploadBanner(bytes: Data, mimeType: String) async throws -> ProfileEditResult {
        guard let fileExtension = Self.imageExtension(mimeType) else { return .unsupported }
        if bytes.count > ProfileImageLimits.bannerBytes { return .tooLarge }
        let result = try await attemptResult { [api, uploadClient] in
            let upload = try await api.backgroundImageUploadUrl(request: ImageUploadRequestDTO(imageExt: fileExtension, imageLength: Int64(bytes.count)))
            try await uploadClient.putPresigned(url: upload.presignedUrl, bytes: bytes, mimeType: "image/\(fileExtension)")
            try await api.updateProfile(request: UpdateProfileRequestDTO(backgroundImageUrl: upload.backgroundImageUrl))
            return upload.backgroundImageUrl
        }
        switch result {
        case let .failure(error):
            return Self.isSubscriptionError(error) ? .needsCloud : .failed
        case let .success(url):
            account.update { $0.editing(backgroundImageUrl: .some(url)) }
            return .saved
        }
    }

    public func removeBanner() async throws -> ProfileEditResult {
        if try await attempt({ try await api.updateProfileFields(body: ["backgroundImageUrl": .null]) }) == nil { return .failed }
        account.update { $0.editing(backgroundImageUrl: .some(nil)) }
        return .saved
    }

    public func reportUser(userId: String, reason: ReportReason, description: String) async throws -> Bool {
        try await attempt {
            try await api.reportUser(userId: userId, request: ReportRequestDTO(reason: reason.apiValue, description: description.trimmed))
        } != nil
    }

    public func reportSouvenir(ownerId: String, souvenirId: String, reason: ReportReason, description: String) async throws -> Bool {
        try await attempt {
            try await api.reportSouvenir(
                userId: ownerId,
                souvenirId: souvenirId,
                request: ReportRequestDTO(reason: reason.apiValue, description: description.trimmed.nonEmpty)
            )
        } != nil
    }

    // MARK: Helpers

    private static func imageExtension(_ mimeType: String) -> String? {
        switch mimeType.lowercased() {
        case "image/png": "png"
        case "image/jpeg", "image/jpg": "jpeg"
        case "image/webp": "webp"
        case "image/gif": "gif"
        default: nil
        }
    }

    private static func isSubscriptionError(_ error: any Error) -> Bool {
        guard case let .http(_, body, _)? = error as? APIError else { return false }
        return String(decoding: body, as: UTF8.self).contains("subscription/")
    }

    /// Other users' friend lists don't always say who's online; no orb then, rather than a wrong one.
    private static func toProfileFriend(_ dto: UserFriendDTO) -> Friend {
        var friend = dto.toFriend()
        if dto.isOnline == nil && dto.currentGame == nil { friend.presence = .unknown }
        return friend
    }

    /// The API answers with an empty body (or `null`) when the viewer can't see the souvenirs.
    private static func decodeSouvenirs(_ body: Data) throws -> SouvenirsResponseDTO? {
        let text = String(decoding: body, as: UTF8.self)
        if text.isBlank || text == "null" { return nil }
        do {
            return try HydraJSON.decoder().decode(SouvenirsResponseDTO.self, from: body)
        } catch {
            throw APIError.decoding("GET souvenirs: \(error)")
        }
    }

    private func badgeCatalogue(_ locale: String) async throws -> [String: BadgeDTO] {
        if let cached = cachedBadges.withLock({ $0 }), cached.locale == locale { return cached.entries }
        let api = api
        let list: [BadgeDTO] = try await offline.fetch(.browse, key: "badges-\(locale)") {
            try await api.badges(locale: locale)
        }
        let entries = Dictionary(list.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
        cachedBadges.withLock { $0 = (locale, entries) }
        return entries
    }

    private static func ownProfile(of me: MeDTO, friendCount: Int) -> UserProfile {
        var profile = placeholder(me.toSummary())
        profile.backgroundUrl = me.backgroundImageUrl
        profile.friendCode = me.id
        profile.presence = .online
        profile.stats = ProfileStats(games: 0, playtimeHours: 0, friends: friendCount)
        profile.bio = me.bio ?? ""
        return profile
    }

    private static func placeholder(_ user: UserSummary) -> UserProfile {
        UserProfile(
            user: user,
            backgroundUrl: nil,
            friendCode: nil,
            presence: .unknown,
            currentGame: nil,
            stats: ProfileStats(games: 0, playtimeHours: 0, friends: 0),
            relation: .myself,
            recentGames: [],
            reviews: [],
            souvenirs: []
        )
    }

    private static let guest = UserSummary(id: ProfileRepositoryConstants.guestId, displayName: "Guest", avatarUrl: nil, isCloudSubscriber: false)
    private static let displayNameLength = 3...50
}

private extension ProfileLibrarySort {
    var apiValue: String {
        switch self {
        case .playedRecently: "playedRecently"
        case .playtime: "playtime"
        case .achievements: "achievementCount"
        }
    }
}

private extension ProfileLibraryPlatform {
    /// Kotlin's enum `name`, which the saved copy's key uses.
    var kotlinName: String {
        switch self {
        case .all: "All"
        case .pc: "Pc"
        case .classics: "Classics"
        }
    }
}

private extension SouvenirSort {
    var apiValue: String {
        switch self {
        case .recent: "recent"
        case .oldest: "oldest"
        case .rarest: "rare"
        }
    }
}

private extension ReportReason {
    var apiValue: String {
        switch self {
        case .hate: "hate"
        case .sexualContent: "sexual_content"
        case .violence: "violence"
        case .spam: "spam"
        case .other: "other"
        }
    }
}
