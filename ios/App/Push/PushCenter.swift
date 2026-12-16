import Foundation
import Observation
import UserNotifications
import os
import HydraData
import HydraModel
import HydraUI

/// Where a tapped push leads. Android's `PushTarget`.
enum PushTarget: Hashable {
    case conversation(UserSummary)
    case officialChat
    case notification(NotificationKind)
    /// The notification couldn't be read back; its list opens instead (iOS only, see `open`).
    case notifications

    /// The tab whose stack the screen goes on, and the screen. Chats live under Friends; the
    /// inbox and what its notifications open live under Home, where its bell is.
    var destination: (tab: AppTab, route: AppRoute) {
        switch self {
        case let .conversation(friend):
            (.friends, .conversation(
                friendId: friend.id,
                displayName: friend.displayName,
                avatarURL: friend.avatarUrl.flatMap(URL.init(string:)),
                isCloudSubscriber: friend.isCloudSubscriber
            ))
        case .officialChat:
            (.friends, .officialChat)
        case let .notification(kind):
            (.home, Self.route(for: kind) ?? .notifications)
        case .notifications:
            (.home, .notifications)
        }
    }

    /// Android's `launchSingleTop` for chats: the chat already on top isn't opened twice.
    var singleTop: Bool {
        switch self {
        case .conversation, .officialChat: true
        case .notification, .notifications: false
        }
    }

    /// The screen a notification opens, nil for none (the inbox opens). Android's
    /// `openNotificationTarget`, as `PushNavigationEffect` calls it.
    static func route(for kind: NotificationKind) -> AppRoute? {
        let myProfile = AppRoute.profile(userId: ProfileRepositoryConstants.selfId)
        switch kind {
        case let .friendRequestReceived(user), let .friendRequestAccepted(user):
            return .profile(
                userId: user.id,
                displayName: user.displayName,
                avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
                isCloudSubscriber: user.isCloudSubscriber
            )
        case let .reviewUpvoted(gameId, _, reviewId, _),
             let .reviewReplied(gameId, _, reviewId, _),
             let .replyUpvoted(gameId, _, reviewId, _):
            return .reviewThread(gameId: gameId, reviewId: reviewId)
        case .badgeReceived:
            return myProfile
        case let .souvenirLiked(_, _, _, ownerId, souvenirId):
            guard let ownerId, let souvenirId else { return myProfile }
            return .profile(userId: ownerId, souvenirId: souvenirId)
        case let .retroAchievementsSyncFailed(gameId, _):
            return gameId.map { .game(gameId: $0) }
        case let .screenshotLiked(_, _, target), let .screenshotCommented(_, _, target), let .screenshotCommentUpvoted(_, _, target):
            return target.map { .screenshot(ownerId: $0.ownerId, screenshotId: $0.screenshotId) }
        case let .cloudGiftReceived(_, _, giftId):
            return giftId.map { .cloudGift(giftId: $0) }
        case .retroAchievementsCredentialsInvalid, .retroAchievementsCredentialsRestored, .other:
            return nil
        }
    }
}

/// The push side of Android's `HydraAppViewModel`: opening a tapped push (`openPush`,
/// `pushTarget`, `consumePushTarget`) and asking for the notification permission once
/// (`pushAvailable`, `claimNotificationPermissionPrompt`, `NotificationPermissionEffect`).
@Observable
final class PushCenter {
    /// A target waiting for the tabs to open it. A new id each time, so the same target twice opens twice.
    struct Pending: Identifiable, Equatable {
        let id = UUID()
        let target: PushTarget
    }

    private static let logger = Logger(subsystem: "gg.hydralauncher.mobile", category: "Push")

    /// How long a chat push waits for the friend list, for the friend's avatar and name.
    private static let friendLookup: Duration = .milliseconds(500)

    private(set) var pending: Pending?

    @ObservationIgnored private let push: any PushRepository
    @ObservationIgnored private let preferences: PushPreferences
    @ObservationIgnored private let friends: any FriendsRepository
    @ObservationIgnored private let notifications: any NotificationsRepository
    @ObservationIgnored private let analytics: Analytics
    @ObservationIgnored private let center: UNUserNotificationCenter

    init(
        push: any PushRepository,
        preferences: PushPreferences,
        dependencies: HydraDependencies,
        analytics: Analytics,
        center: UNUserNotificationCenter = .current()
    ) {
        self.push = push
        self.preferences = preferences
        friends = dependencies.friends
        notifications = dependencies.notifications
        self.analytics = analytics
        self.center = center
    }

    /// A tapped push. Android's `openPush`, which `MainActivity` calls with the push's data.
    ///
    /// iOS shows a push without running the app, so a push meant for someone else (an account
    /// signed out since) can show; Android drops those before they're drawn. Tapping one opens
    /// the app without going anywhere.
    func open(_ data: [String: String]) {
        Task {
            let kind = data[PushMessage.kind] ?? "?"
            if let recipientId = data[PushMessage.recipientId] {
                guard (try? await push.signedInUserId()) == recipientId else {
                    Self.logger.notice("Tapped a \(kind, privacy: .public) push for another account, not opened")
                    return
                }
            }
            if PushMessage.kinds.contains(kind) { analytics.pushOpened(kind: kind) }
            guard let target = await target(for: data) else {
                Self.logger.notice("Tapped a \(kind, privacy: .public) push that leads nowhere")
                return
            }
            Self.logger.debug("Tapped a \(kind, privacy: .public) push, opening \(String(describing: target), privacy: .private)")
            pending = Pending(target: target)
        }
    }

    func consume(_ handled: Pending) {
        if pending == handled { pending = nil }
    }

    private func target(for data: [String: String]) async -> PushTarget? {
        switch data[PushMessage.kind] {
        case PushMessage.kindChatMessage:
            guard let senderId = data[PushMessage.senderId] else { return nil }
            let known = await firstFriends()?.first { $0.user.id == senderId }?.user
            let friend = known ?? UserSummary(
                id: senderId,
                displayName: data[PushMessage.senderDisplayName] ?? "",
                avatarUrl: nil,
                isCloudSubscriber: false
            )
            return .conversation(friend)
        case PushMessage.kindOfficialMessage:
            return .officialChat
        case PushMessage.kindNotification:
            guard let id = data[PushMessage.notificationId], let type = data[PushMessage.type] else { return nil }
            let notification: HydraNotification
            do {
                notification = try await notifications.fromPush(
                    id: id,
                    type: type,
                    variablesJson: data[PushMessage.variables],
                    pictureUrl: data[PushMessage.pictureUrl],
                    url: data[PushMessage.url]
                )
            } catch {
                // Android's `fromPush` can't fail; here the inbox opens rather than nothing.
                return .notifications
            }
            Task { [notifications] in _ = try? await notifications.markRead(id: id) }
            return .notification(notification.kind)
        default:
            return nil
        }
    }

    /// `withTimeoutOrNull(500) { friendsRepository.friends.first() }`.
    private func firstFriends() async -> [Friend]? {
        let friends = friends
        return await withTaskGroup(of: [Friend]?.self) { group in
            group.addTask {
                for await list in friends.friends() { return list }
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: Self.friendLookup)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    // MARK: Permission

    /// Android's `NotificationPermissionEffect`, which runs while the tabs show: the first time
    /// push is available and notifications aren't allowed, ask, once ever.
    func notificationPermissionEffect() async {
        var last: Bool?
        for await availability in push.availability {
            let available = availability == true
            if available == last { continue }
            last = available
            guard available else { continue }
            let status = await center.notificationSettings().authorizationStatus
            let granted = status == .authorized || status == .provisional || status == .ephemeral
            if !granted, claimNotificationPermissionPrompt() {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
            }
        }
    }

    private func claimNotificationPermissionPrompt() -> Bool {
        if preferences.permissionAsked { return false }
        preferences.permissionAsked = true
        return true
    }
}
