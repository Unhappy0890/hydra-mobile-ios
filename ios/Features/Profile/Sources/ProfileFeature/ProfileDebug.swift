#if DEBUG
import Foundation
import Synchronization
import UIKit
import HydraData
import HydraModel
import HydraUI

/// `-HydraOpen profile.<state>` for screenshots. Tap-only states are opened by the screens
/// (ProfileScreen.swift lists them); the states here change whose profile shows and how it
/// loads, by wrapping the fake profile repository:
///
/// - profile.stranger: Dan, someone you aren't friends with.
/// - profile.private: Dan's profile, set to private.
/// - profile.requestSent / profile.requestReceived: Dan, with a friend request either way.
/// - profile.empty: the routed profile with no games, reviews, gallery, friends or badges.
/// - profile.notFound / profile.error / profile.loading: the profile never loads.
/// - profile.badges: the routed profile with eight badges, and their sheet open.
/// - profile.friends: the routed profile with five friends (banners, games, one you can add), on
///   its page and its friend list.
/// - profile.reportSouvenir: the routed profile with a souvenir, opened in the viewer with its
///   report sheet (the fakes give souvenirs to you only, and you can't report your own).
enum ProfileDebug {
    /// The state after `profile.`, if the launch asked for one.
    static var openState: String? {
        DebugOpen.state(in: "profile")
    }

    static func scenario(userId: String, dependencies: HydraDependencies) -> (userId: String, dependencies: HydraDependencies) {
        guard let state = openState, let mode = Mode(state) else { return (userId, dependencies) }
        let routed = mode.routesToStranger ? FakeData.stranger.id : userId
        let screenshots: any ScreenshotsRepository = mode.isEmpty ? FakeScreenshotsRepository(screenshots: []) : dependencies.screenshots
        let profile = DebugProfileRepository(base: dependencies.profile, mode: mode)
        return (routed, dependencies.replacing(profile: profile, screenshots: screenshots))
    }

    /// A drawn picture for `profile.crop`: a dusk sky over a ridge, wider than a banner.
    static func cropSample() -> CGImage? {
        let size = CGSize(width: 1800, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let colors = [UIColor(red: 0.16, green: 0.22, blue: 0.36, alpha: 1).cgColor, UIColor(red: 0.62, green: 0.42, blue: 0.38, alpha: 1).cgColor]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 800), options: [.drawsAfterEndLocation])
            }
            let ridge = UIBezierPath()
            ridge.move(to: CGPoint(x: 0, y: 900))
            ridge.addLine(to: CGPoint(x: 500, y: 640))
            ridge.addLine(to: CGPoint(x: 900, y: 820))
            ridge.addLine(to: CGPoint(x: 1300, y: 560))
            ridge.addLine(to: CGPoint(x: 1800, y: 860))
            ridge.addLine(to: CGPoint(x: 1800, y: 1200))
            ridge.addLine(to: CGPoint(x: 0, y: 1200))
            ridge.close()
            UIColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1).setFill()
            ridge.fill()
        }.cgImage
    }

    /// You, two of your friends, someone with a request to you, and Eve, whom you can add.
    static let sampleFriends: [Friend] = [
        Friend(user: FakeData.me, presence: .online, currentGame: nil),
        Friend(user: FakeData.bruno, presence: .offline, currentGame: nil, bannerUrl: FakeData.eldenRing.coverUrl),
        Friend(user: FakeData.carla, presence: .online, currentGame: CurrentGame(game: FakeData.summary(FakeData.celeste), sessionMinutes: 30)),
        Friend(user: FakeData.stranger, presence: .offline, currentGame: nil),
        Friend(
            user: UserSummary(id: "u-eve", displayName: "Eve", avatarUrl: nil, isCloudSubscriber: false),
            presence: .online,
            currentGame: CurrentGame(game: FakeData.summary(FakeData.hades), sessionMinutes: 12),
            bannerUrl: FakeData.witcher.coverUrl
        ),
    ]

    enum Mode: Sendable {
        case stranger, locked, requestSent, requestReceived, empty, notFound, error, loading, refreshing, badges, friends, souvenir

        init?(_ state: String) {
            switch state {
            case "stranger": self = .stranger
            case "private": self = .locked
            case "requestSent": self = .requestSent
            case "requestReceived": self = .requestReceived
            case "empty": self = .empty
            case "notFound": self = .notFound
            case "error": self = .error
            case "loading": self = .loading
            case "refreshing": self = .refreshing
            case "badges", "badgeDetail": self = .badges
            case "friends": self = .friends
            case "reportSouvenir": self = .souvenir
            default: return nil
            }
        }

        var routesToStranger: Bool { [.stranger, .locked, .requestSent, .requestReceived].contains(self) }
        var isEmpty: Bool { self == .empty }

        func apply(_ profile: UserProfile) -> UserProfile {
            var profile = profile
            switch self {
            case .locked:
                profile.isPrivate = true
            case .requestSent:
                profile.relation = .requestSent
            case .requestReceived:
                profile.relation = .requestReceived
            case .empty:
                profile.recentGames = []
                profile.reviews = []
                profile.souvenirs = []
                profile.souvenirsTotal = 0
                profile.friends = []
                profile.badges = []
                profile.currentGame = nil
                profile.stats = ProfileStats(games: 0, playtimeHours: 0, friends: 0)
            case .badges:
                let art = [FakeData.witcher, FakeData.eldenRing, FakeData.hades, FakeData.celeste].map(\.coverUrl)
                profile.badges = (0..<8).map { index in
                    Badge(
                        name: "badge-\(index)",
                        title: ["Early supporter", "Cloud subscriber", "Reviewer", "Collector"][index % 4],
                        description: index % 3 == 0 ? "" : "Awarded for being part of Hydra early on.",
                        imageUrl: art[index % art.count],
                        unlockedAt: index == 1 ? 0 : FakeData.now - Int64(index + 1) * 40 * FakeData.day
                    )
                }
            case .friends:
                profile.friends = ProfileDebug.sampleFriends
                profile.stats.friends = ProfileDebug.sampleFriends.count
            case .souvenir:
                if profile.relation != .myself && profile.souvenirs.isEmpty {
                    profile.souvenirs = [FakeProfileRepository.sampleSouvenir]
                    profile.souvenirsTotal = 1
                }
            case .stranger, .notFound, .error, .loading, .refreshing:
                break
            }
            return profile
        }
    }
}

/// The fake profile repository with a debug scenario laid over its profiles and pages.
private final class DebugProfileRepository: ProfileRepository {
    let base: any ProfileRepository
    let mode: ProfileDebug.Mode
    private let loads = Mutex(0)
    private static let refreshDelay: Duration = .seconds(3)

    init(base: any ProfileRepository, mode: ProfileDebug.Mode) {
        self.base = base
        self.mode = mode
    }

    func me() -> AsyncStream<UserProfile> { base.me() }

    func badgeNames() async throws -> Set<String>? { try await base.badgeNames() }

    func profile(userId: String) -> AsyncThrowingStream<UserProfile, any Error> {
        let mode = mode
        let reloading = loads.withLock { loads in
            loads += 1
            return mode == .refreshing && loads > 1
        }
        switch mode {
        case .notFound:
            return AsyncThrowingStream { $0.finish(throwing: NotFoundError("No profile \(userId)")) }
        case .error:
            return AsyncThrowingStream { $0.finish(throwing: URLError(.notConnectedToInternet)) }
        case .loading:
            return AsyncThrowingStream { continuation in
                let task = Task {
                    try? await Task.sleep(for: .seconds(60 * 60))
                    continuation.finish()
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        default:
            let upstream = base.profile(userId: userId)
            return AsyncThrowingStream { continuation in
                let task = Task {
                    do {
                        if reloading { try await Task.sleep(for: DebugProfileRepository.refreshDelay) }
                        for try await profile in upstream {
                            var profile = mode.apply(profile)
                            if reloading { profile.bio = "Refreshed just now." }
                            continuation.yield(profile)
                        }
                        continuation.finish()
                    } catch {
                        continuation.finish(throwing: error)
                    }
                }
                continuation.onTermination = { _ in task.cancel() }
            }
        }
    }

    func libraryPage(userId: String, sort: ProfileLibrarySort, platform: ProfileLibraryPlatform, skip: Int, take: Int) async throws -> ProfileLibraryPage {
        if mode.isEmpty { return ProfileLibraryPage(games: [], pinned: [], total: 0, nextSkip: nil) }
        return try await base.libraryPage(userId: userId, sort: sort, platform: platform, skip: skip, take: take)
    }

    func souvenirPage(userId: String, sort: SouvenirSort, skip: Int, take: Int) async throws -> SouvenirPage {
        if mode.isEmpty { return SouvenirPage(souvenirs: [], total: 0, nextSkip: nil, hidden: nil, limitReached: false) }
        if mode == .locked { return SouvenirPage(souvenirs: [], total: 0, nextSkip: nil, hidden: .private, limitReached: false) }
        return try await base.souvenirPage(userId: userId, sort: sort, skip: skip, take: take)
    }

    func friendPage(userId: String, skip: Int, take: Int) async throws -> FriendPage {
        if mode.isEmpty { return FriendPage(friends: [], total: 0, nextSkip: nil) }
        if mode == .friends {
            let friends = ProfileDebug.sampleFriends
            let end = min(skip + take, friends.count)
            return FriendPage(friends: Array(friends[min(skip, end)..<end]), total: friends.count, nextSkip: end < friends.count ? end : nil)
        }
        return try await base.friendPage(userId: userId, skip: skip, take: take)
    }

    func toggleSouvenirLike(ownerId: String, souvenirId: String) async throws -> Bool {
        try await base.toggleSouvenirLike(ownerId: ownerId, souvenirId: souvenirId)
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

private extension HydraDependencies {
    func replacing(profile: any ProfileRepository, screenshots: any ScreenshotsRepository) -> HydraDependencies {
        HydraDependencies(
            environment: environment, api: api, catalogue: catalogue, library: library,
            librarySearchHistory: librarySearchHistory, friends: friends, chat: chat, officialChat: officialChat,
            profile: profile, recompilations: recompilations, cloud: cloud, leaderboards: leaderboards,
            screenshots: screenshots, notifications: notifications, displayPreferences: displayPreferences,
            searchHistory: searchHistory, settings: settings, session: session, onboarding: onboarding,
            networkMonitor: networkMonitor, push: push
        )
    }
}
#endif
