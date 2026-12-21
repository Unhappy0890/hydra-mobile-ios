import Foundation
import HydraData
import HydraModel
import HydraUI

/// What a notification says, Android's `Resources.notificationText`.
public func notificationText(for kind: NotificationKind) -> String {
    switch kind {
    case let .friendRequestReceived(user):
        return String(localized: "\(user.displayName) sent you a friend request", bundle: #bundle)
    case let .friendRequestAccepted(user):
        return String(localized: "\(user.displayName) accepted your friend request", bundle: #bundle)
    case let .badgeReceived(badgeTitle):
        return String(localized: "You earned a new badge: \(badgeTitle)", bundle: #bundle)
    case let .reviewUpvoted(_, gameTitle, _, count):
        return String(localized: "Your review of \(gameTitle) got \(count) upvotes", bundle: #bundle)
    case let .reviewReplied(_, gameTitle, _, authorName):
        return String(localized: "\(authorName) replied to your review of \(gameTitle)", bundle: #bundle)
    case let .replyUpvoted(_, gameTitle, _, count):
        return String(localized: "Your reply on \(gameTitle) got \(count) upvotes", bundle: #bundle)
    case let .souvenirLiked(gameTitle, achievementName, count, _, _):
        let name = achievementName ?? gameTitle
        return String(localized: "\(count) people liked your souvenir of \(name)", bundle: #bundle)
    case let .screenshotLiked(_, count, _):
        return String(localized: "\(count) people liked your screenshot", bundle: #bundle)
    case let .screenshotCommented(_, commenterName, _):
        return String(localized: "\(commenterName) commented on your screenshot", bundle: #bundle)
    case let .screenshotCommentUpvoted(_, count, _):
        return String(localized: "Your comment got \(count) upvotes", bundle: #bundle)
    case let .cloudGiftReceived(buyerName, months, _):
        return String(localized: "\(buyerName) gifted you \(months) months of Hydra Cloud", bundle: #bundle)
    case let .retroAchievementsSyncFailed(_, gameTitle):
        return String(localized: "Couldn't sync RetroAchievements for \(gameTitle)", bundle: #bundle)
    case .retroAchievementsCredentialsInvalid:
        return String(localized: "Your RetroAchievements login stopped working. Reconnect it on desktop.", bundle: #bundle)
    case .retroAchievementsCredentialsRestored:
        return String(localized: "Your RetroAchievements connection works again", bundle: #bundle)
    case .other:
        return String(localized: "You have a new notification", bundle: #bundle)
    }
}

/// The screen a notification opens, or nil when it opens none. Android's `openNotificationTarget`,
/// as a value: the caller pushes the route on the Home tab's stack (where the bell lives) and
/// marks the notification read. Screenshots open alone, with nothing to browse between.
public func notificationRoute(for kind: NotificationKind) -> AppRoute? {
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

/// `notificationRoute(for:)` for a whole notification.
public func notificationRoute(for notification: HydraNotification) -> AppRoute? {
    notificationRoute(for: notification.kind)
}
