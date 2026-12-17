import Foundation
import HydraModel
import HydraNetwork
import Testing

@testable import HydraData

@Suite struct ProfileMappingTests {
    @Test func friendsShowPresenceFromGameAndOnlineFlag() throws {
        let playing = try dto(UserFriendDTO.self, """
            {"id":"u1","displayName":"A","backgroundImageUrl":"banner",
             "currentGame":{"objectId":"1","shop":"steam","title":"G","sessionDurationInSeconds":125}}
            """).toFriend()
        #expect(playing.presence == .inGame)
        #expect(playing.user.isCloudSubscriber)
        #expect(playing.bannerUrl == "banner")
        #expect(playing.currentGame?.sessionMinutes == 2)
        #expect(playing.currentGame?.game.id == "steam:1")

        #expect(try dto(UserFriendDTO.self, #"{"id":"u","displayName":"A","isOnline":true}"#).toFriend().presence == .online)
        #expect(try dto(UserFriendDTO.self, #"{"id":"u","displayName":"A"}"#).toFriend().presence == .offline)
    }

    @Test func friendRequestsKeepTheirDirection() throws {
        let sent = try dto(FriendRequestDTO.self, #"{"id":"r","displayName":"B","type":"SENT","createdAt":"2025-01-01T00:00:00.000Z"}"#).toModel()
        #expect(sent.direction == .sent)
        #expect(sent.createdAt == 1_735_689_600_000)
        #expect(sent.user.id == "r")
        let received = try dto(FriendRequestDTO.self, #"{"id":"r","displayName":"B","type":"RECEIVED"}"#).toModel()
        #expect(received.direction == .received)
        #expect(received.createdAt == 0)
    }

    @Test func cloudSubscriptionFollowsTheExpiry() throws {
        let now: Int64 = 1_700_000_000_000
        func me(_ subscription: String) throws -> MeDTO {
            try dto(#"{"id":"u","displayName":"M","subscription":\#(subscription)}"#)
        }
        let active = try me(#"{"status":"active","expiresAt":"2030-01-01T00:00:00.000Z"}"#)
        #expect(active.cloudSubscription(now: now) == CloudSubscription(expiresAt: 1_893_456_000_000, active: true, renewing: true))
        #expect(active.cloudExpiresAt(now: now) == 1_893_456_000_000)
        #expect(active.toSummary().isCloudSubscriber)

        let lapsed = try me(#"{"status":"active","expiresAt":"2020-01-01T00:00:00.000Z"}"#)
        #expect(lapsed.cloudSubscription(now: now) == CloudSubscription(expiresAt: 1_577_836_800_000, active: false, renewing: false))
        #expect(lapsed.cloudExpiresAt(now: now) == nil)
        #expect(!lapsed.toSummary().isCloudSubscriber)

        let cancelled = try me(#"{"status":"canceled","expiresAt":"2030-01-01T00:00:00.000Z"}"#)
        #expect(cancelled.cloudSubscription(now: now)?.renewing == false)
        #expect(try me("null").cloudSubscription(now: now) == nil)
        #expect(try me(#"{"expiresAt":"junk"}"#).cloudSubscription(now: now) == nil)
    }

    @Test func enumsRoundTripThroughTheirApiValues() {
        #expect(visibilityOf("FRIENDS") == .friendsOnly)
        #expect(visibilityOf("PRIVATE") == .private)
        #expect(visibilityOf(nil) == .public)
        #expect(visibilityOf("anything") == .public)
        #expect(ProfileVisibility.allCases.map { visibilityOf($0.apiValue) } == ProfileVisibility.allCases)
        #expect(commentsPolicyOf("NOBODY") == .nobody)
        #expect(commentsPolicyOf("x") == nil)
        #expect(CommentsPolicy.allCases.map { commentsPolicyOf($0.apiValue) } == CommentsPolicy.allCases.map { Optional($0) })
    }
}
