#if DEBUG
import Foundation
import HydraData
import HydraModel

/// `-HydraOpen friends.<state>` (Debug only): states of the Friends tab that need a tap, or data
/// the default fakes don't have. The list is at the top of `FriendsScreen.swift`.
enum FriendsDebug {
    static var state: String? {
        guard let name = UserDefaults.standard.string(forKey: "HydraOpen"), name.hasPrefix("friends.") else { return nil }
        return String(name.dropFirst("friends.".count))
    }

    /// The friends repository, swapped for one seeded for `state` when the fakes can't show it.
    static func friends(replacing repository: any FriendsRepository) -> any FriendsRepository {
        switch state {
        case "banners":
            let eve = UserSummary(id: "u-eve", displayName: "Eve", avatarUrl: nil, isCloudSubscriber: true)
            let dan = FakeData.stranger
            return FakeFriendsRepository(
                friends: FakeData.friends.map { friend in
                    var friend = friend
                    if friend.user.id == FakeData.carla.id { friend.bannerUrl = FakeData.eldenRing.heroUrl }
                    return friend
                } + [
                    Friend(user: eve, presence: .inGame, currentGame: CurrentGame(game: FakeData.summary(FakeData.hades), sessionMinutes: 12), bannerUrl: FakeData.hades.heroUrl),
                    Friend(user: dan, presence: .offline, currentGame: nil, bannerUrl: FakeData.witcher.heroUrl),
                ],
                requests: [],
                directory: FakeData.users + [eve]
            )
        case "lookup.new", "lookup.sent":
            // Nobody has asked Dan yet, so his code offers "Send request".
            return FakeFriendsRepository(requests: [])
        default:
            return repository
        }
    }

    /// The Recent section's paging, held in one state.
    static var paging: ConversationPaging? {
        switch state {
        case "olderLoading": ConversationPaging(firstPageLoaded: true, loadingOlder: true, hasOlder: true)
        case "olderFailed": ConversationPaging(firstPageLoaded: true, olderFailed: true, hasOlder: true)
        case "firstPageFailed": ConversationPaging(firstPageFailed: true)
        default: nil
        }
    }

    /// The code `lookup.*` types into the Add friend sheet.
    static var lookupCode: String? {
        switch state {
        case "lookup": "UANA1234"
        case "lookup.pending", "lookup.new", "lookup.sent": "UDAN1234"
        case "lookup.missing": "ZZZZ9999"
        default: nil
        }
    }
}
#endif
