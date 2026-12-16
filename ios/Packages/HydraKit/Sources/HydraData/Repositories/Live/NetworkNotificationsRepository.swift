import Foundation
import HydraModel
import HydraNetwork
import Synchronization

/// The notification inbox. Port of Android's `NetworkNotificationsRepository`.
public final class NetworkNotificationsRepository: NotificationsRepository {
    private static let unreadFilter = "unread"
    private static let badgeReceived = "BADGE_RECEIVED"
    private static let pushBadgeTitlesTimeout = Duration.seconds(3)

    private let api: HydraAPI
    private let session: any SessionRepository
    private let unread = ValueBroadcast(0)
    private let changeHub = SignalHub<Void>(buffer: 4)
    /// The device locale the titles were loaded for, and the titles by badge name.
    private let badgeTitles = Mutex<(locale: String, titles: [String: String])?>(nil)
    private let observations = Mutex<[Task<Void, Never>]>([])

    /// `notificationSignals` is the chat repository's `notificationSignals`: it fires when a realtime
    /// notification arrives. It's called once, here, so nothing sent after construction is missed.
    public init(api: HydraAPI, session: any SessionRepository, notificationSignals: @Sendable () -> AsyncStream<Void>) {
        self.api = api
        self.session = session
        let signals = notificationSignals()
        let unread = unread
        let changeHub = changeHub
        let followSession = Task { [api] in
            await session.signedIn.collectLatest { signedIn in
                unread.send(0)
                if signedIn { try? await Self.refreshCount(api: api, session: session, unread: unread) }
            }
        }
        let followSignals = Task { [api] in
            for await _ in signals {
                guard session.currentSignedIn else { continue }
                try? await Self.refreshCount(api: api, session: session, unread: unread)
                changeHub.emit()
            }
        }
        observations.withLock { $0 = [followSession, followSignals] }
    }

    deinit {
        for task in observations.withLock({ $0 }) { task.cancel() }
    }

    public var unreadCount: AsyncStream<Int> { unread.stream() }

    public var currentUnreadCount: Int { unread.value }

    public func changes() -> AsyncStream<Void> { changeHub.stream() }

    public func refreshCount() async throws {
        try await Self.refreshCount(api: api, session: session, unread: unread)
    }

    private static func refreshCount(api: HydraAPI, session: any SessionRepository, unread: ValueBroadcast<Int>) async throws {
        guard session.currentSignedIn else { return }
        if let count = try await attempt({ try await api.notificationCount() }) {
            unread.send(count.count ?? 0)
        }
    }

    public func page(skip: Int, take: Int, unreadOnly: Bool) async throws -> NotificationPage {
        let response = try await api.notifications(take: take, skip: skip, filter: unreadOnly ? Self.unreadFilter : nil)
        let titles = try await badges()
        let items = response.notifications ?? []
        let loaded = skip + items.count
        return NotificationPage(
            notifications: items.map { $0.toModel(badgeTitles: titles) },
            total: response.pagination?.total ?? 0,
            nextSkip: (response.pagination?.hasMore ?? false) && !items.isEmpty ? loaded : nil
        )
    }

    public func markRead(id: String) async throws -> Bool {
        let saved = try await attempt { try await api.markNotificationRead(id: id, request: MarkNotificationReadDTO(id: id)) } != nil
        if saved { unread.update { $0 = max($0 - 1, 0) } }
        try await refreshCount()
        return saved
    }

    public func markAllRead() async throws -> Bool {
        let saved = try await attempt { try await api.markAllNotificationsRead() } != nil
        if saved { unread.send(0) }
        return saved
    }

    public func delete(id: String, wasUnread: Bool) async throws -> Bool {
        let saved = try await attempt { try await api.deleteNotification(id: id) } != nil
        if saved, wasUnread { unread.update { $0 = max($0 - 1, 0) } }
        return saved
    }

    public func clearAll() async throws -> Bool {
        let saved = try await attempt { try await api.deleteAllNotifications() } != nil
        if saved { unread.send(0) }
        return saved
    }

    public func fromPush(id: String, type: String, variablesJson: String?, pictureUrl: String?, url: String?) async throws -> HydraNotification {
        let variables: JSONObject = variablesJson
            .flatMap { try? HydraJSON.decoder().decode(JSONValue.self, from: Data($0.utf8)) }
            .flatMap(\.objectValue) ?? [:]
        var titles: [String: String] = [:]
        if type == Self.badgeReceived {
            titles = try await withTimeout(Self.pushBadgeTitlesTimeout) { try await self.badges() } ?? [:]
        }
        return NotificationDTO(id: id, type: type, variables: variables, pictureUrl: pictureUrl, url: url).toModel(badgeTitles: titles)
    }

    /// Badge titles by name for the device locale, loaded once per locale; empty when the load fails.
    private func badges() async throws -> [String: String] {
        let locale = DeviceLocale.current.identifier(.bcp47)
        if let known = badgeTitles.withLock({ $0 }), known.locale == locale { return known.titles }
        guard let badges = try await attempt({ try await api.badges(locale: locale) }) else { return [:] }
        var titles: [String: String] = [:]
        for badge in badges { titles[badge.name] = badge.title.nonBlank ?? badge.name }
        badgeTitles.withLock { $0 = (locale, titles) }
        return titles
    }
}

/// Kotlin's `MutableSharedFlow<T>(extraBufferCapacity = n)`: no replay, events while nobody
/// listens are dropped, and a subscriber `buffer` behind loses the oldest ones.
final class SignalHub<Element: Sendable>: Sendable {
    private let buffer: Int
    private let subscribers = Mutex<[UUID: AsyncStream<Element>.Continuation]>([:])

    init(buffer: Int) {
        self.buffer = buffer
    }

    func stream() -> AsyncStream<Element> {
        AsyncStream(bufferingPolicy: .bufferingNewest(buffer)) { continuation in
            let id = UUID()
            subscribers.withLock { $0[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                self?.subscribers.withLock { _ = $0.removeValue(forKey: id) }
            }
        }
    }

    func emit(_ element: Element) {
        subscribers.withLock { for continuation in $0.values { continuation.yield(element) } }
    }
}

extension SignalHub where Element == Void {
    func emit() { emit(()) }
}

/// Kotlin's `withTimeoutOrNull`: the result, or nil when `body` doesn't finish in time. Failures of
/// `body` pass through, as in Kotlin.
private func withTimeout<T: Sendable>(_ timeout: Duration, _ body: @escaping @Sendable () async throws -> T) async throws -> T? {
    try await withThrowingTaskGroup(of: T?.self) { group in
        group.addTask { try await body() }
        group.addTask {
            try await Task.sleep(for: timeout)
            return nil
        }
        defer { group.cancelAll() }
        return try await group.next() ?? nil
    }
}

extension NotificationDTO {
    func toModel(badgeTitles: [String: String]) -> HydraNotification {
        let vars = variables ?? [:]
        func text(_ key: String) -> String? { vars[key]?.content.nonBlank }
        func number(_ key: String) -> Int { vars[key]?.content.flatMap { Int($0) } ?? 0 }
        func gameId() -> String? {
            guard let shop = text("shop"), let objectId = text("objectId") else { return nil }
            return Game.id(shop: shop, objectId: objectId)
        }
        func screenshotTarget() -> ScreenshotTarget? {
            guard let owner = url.flatMap({ hierarchicalQueryParameter($0, "userId") }).nonBlank else { return nil }
            guard let screenshot = url.flatMap({ hierarchicalQueryParameter($0, "screenshot") }).nonBlank ?? text("screenshotId") else {
                return nil
            }
            return ScreenshotTarget(ownerId: owner, screenshotId: screenshot)
        }
        func user(_ idKey: String, _ nameKey: String) -> UserSummary? {
            guard let userId = text(idKey) else { return nil }
            return UserSummary(id: userId, displayName: text(nameKey) ?? "", avatarUrl: pictureUrl, isCloudSubscriber: false)
        }
        func reviewTarget(_ build: (_ gameId: String, _ gameTitle: String, _ reviewId: String) -> NotificationKind) -> NotificationKind? {
            guard let game = gameId(), let review = text("reviewId") else { return nil }
            return build(game, text("gameTitle") ?? "", review)
        }
        let resolved: NotificationKind? = switch type {
        case "FRIEND_REQUEST_RECEIVED":
            user("senderId", "senderDisplayName").map { .friendRequestReceived(user: $0) }
        case "FRIEND_REQUEST_ACCEPTED":
            user("accepterId", "accepterDisplayName").map { .friendRequestAccepted(user: $0) }
        case "BADGE_RECEIVED":
            text("badgeName").map { .badgeReceived(badgeTitle: badgeTitles[$0] ?? $0) }
        case "REVIEW_UPVOTE":
            reviewTarget { .reviewUpvoted(gameId: $0, gameTitle: $1, reviewId: $2, count: number("upvoteCount")) }
        case "REVIEW_ANSWER":
            reviewTarget { .reviewReplied(gameId: $0, gameTitle: $1, reviewId: $2, authorName: text("answerAuthorDisplayName") ?? "") }
        case "REVIEW_ANSWER_UPVOTE":
            reviewTarget { .replyUpvoted(gameId: $0, gameTitle: $1, reviewId: $2, count: number("upvoteCount")) }
        case "SOUVENIR_LIKE":
            .souvenirLiked(
                gameTitle: text("gameTitle") ?? "",
                achievementName: text("primaryAchievementName") ?? text("achievementName"),
                count: number("likeCount"),
                ownerId: url.flatMap { hierarchicalQueryParameter($0, "userId") }.nonBlank,
                souvenirId: text("souvenirId")
            )
        case "SCREENSHOT_LIKE":
            .screenshotLiked(gameTitle: text("gameTitle"), count: number("likeCount"), target: screenshotTarget())
        case "SCREENSHOT_COMMENT":
            .screenshotCommented(gameTitle: text("gameTitle"), commenterName: text("commenterDisplayName") ?? "", target: screenshotTarget())
        case "SCREENSHOT_COMMENT_UPVOTE":
            .screenshotCommentUpvoted(gameTitle: text("gameTitle"), count: number("upvoteCount"), target: screenshotTarget())
        case "CLOUD_GIFT_RECEIVED":
            .cloudGiftReceived(buyerName: text("buyerDisplayName") ?? "", months: number("durationMonths"), giftId: text("giftId"))
        case "RETROACHIEVEMENTS_SYNC_FAILED":
            .retroAchievementsSyncFailed(gameId: gameId(), gameTitle: text("gameTitle") ?? "")
        case "RETROACHIEVEMENTS_CREDENTIALS_INVALID":
            .retroAchievementsCredentialsInvalid
        case "RETROACHIEVEMENTS_CREDENTIALS_RESTORED":
            .retroAchievementsCredentialsRestored
        default:
            nil
        }
        return HydraNotification(
            id: id,
            kind: resolved ?? .other(type: type),
            pictureUrl: pictureUrl,
            isRead: isRead ?? false,
            createdAt: parseInstant(createdAt ?? "")
        )
    }
}

/// `Uri.parse(url).takeIf { it.isHierarchical }?.getQueryParameter(name)`: the first value of
/// `name`, percent-decoded with `+` as a space; nil for opaque URIs such as `mailto:x`.
func hierarchicalQueryParameter(_ url: String, _ name: String) -> String? {
    var rest = Substring(url)
    if let hash = rest.firstIndex(of: "#") { rest = rest[..<hash] }
    // An absolute URI is hierarchical only when what follows its scheme starts with a slash.
    if let colon = rest.firstIndex(where: { ":/?".contains($0) }), rest[colon] == ":" {
        let after = rest.index(after: colon)
        guard after < rest.endIndex, rest[after] == "/" else { return nil }
    }
    guard let question = rest.firstIndex(of: "?") else { return nil }
    let query = rest[rest.index(after: question)...]
    for pair in query.split(separator: "&", omittingEmptySubsequences: true) {
        let key = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard decodeQueryComponent(key[0]) == name else { continue }
        return key.count > 1 ? decodeQueryComponent(key[1]) : ""
    }
    return nil
}

private func decodeQueryComponent(_ value: Substring) -> String {
    let spaced = value.replacingOccurrences(of: "+", with: " ")
    return spaced.removingPercentEncoding ?? spaced
}
