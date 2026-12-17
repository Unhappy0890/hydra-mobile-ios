import Foundation
import HydraData
import HydraModel
import HydraUI

/// What a notification says, Android's `Resources.notificationText`. English plurals: one for 1,
/// other for everything else.
public func notificationText(for kind: NotificationKind) -> String {
    func plural(_ count: Int, one: String, other: String) -> String { count == 1 ? one : other }
    switch kind {
    case let .friendRequestReceived(user):
        return "\(user.displayName) sent you a friend request"
    case let .friendRequestAccepted(user):
        return "\(user.displayName) accepted your friend request"
    case let .badgeReceived(badgeTitle):
        return "You earned a new badge: \(badgeTitle)"
    case let .reviewUpvoted(_, gameTitle, _, count):
        return plural(
            count,
            one: "Your review of \(gameTitle) got an upvote",
            other: "Your review of \(gameTitle) got \(count) upvotes"
        )
    case let .reviewReplied(_, gameTitle, _, authorName):
        return "\(authorName) replied to your review of \(gameTitle)"
    case let .replyUpvoted(_, gameTitle, _, count):
        return plural(
            count,
            one: "Your reply on \(gameTitle) got an upvote",
            other: "Your reply on \(gameTitle) got \(count) upvotes"
        )
    case let .souvenirLiked(gameTitle, achievementName, count, _, _):
        let name = achievementName ?? gameTitle
        return plural(
            count,
            one: "Someone liked your souvenir of \(name)",
            other: "\(count) people liked your souvenir of \(name)"
        )
    case let .screenshotLiked(_, count, _):
        return plural(count, one: "Someone liked your screenshot", other: "\(count) people liked your screenshot")
    case let .screenshotCommented(_, commenterName, _):
        return "\(commenterName) commented on your screenshot"
    case let .screenshotCommentUpvoted(_, count, _):
        return plural(count, one: "Your comment got an upvote", other: "Your comment got \(count) upvotes")
    case let .cloudGiftReceived(buyerName, months, _):
        return plural(
            months,
            one: "\(buyerName) gifted you \(months) month of Hydra Cloud",
            other: "\(buyerName) gifted you \(months) months of Hydra Cloud"
        )
    case let .retroAchievementsSyncFailed(_, gameTitle):
        return "Couldn't sync RetroAchievements for \(gameTitle)"
    case .retroAchievementsCredentialsInvalid:
        return "Your RetroAchievements login stopped working. Reconnect it on desktop."
    case .retroAchievementsCredentialsRestored:
        return "Your RetroAchievements connection works again"
    case .other:
        return "You have a new notification"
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
