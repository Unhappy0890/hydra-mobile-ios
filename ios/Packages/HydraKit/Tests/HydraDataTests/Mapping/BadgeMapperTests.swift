import HydraModel
import HydraNetwork
import Testing

@testable import HydraData

@Suite struct BadgeMapperTests {
    private let catalogue: [String: BadgeDTO] = Dictionary(uniqueKeysWithValues: [
        BadgeDTO(name: "TESTER", title: "Guinea Pig", description: "Member of the testing team", badge: BadgeImageDTO(url: "https://cdn.example/tester.png")),
        BadgeDTO(name: "THEME_CREATOR", title: "First-Time Artist", description: "Submitted a theme to the store", badge: BadgeImageDTO(url: "https://cdn.example/theme.webp")),
        BadgeDTO(name: "NO_ART", title: "No art", description: "Missing its image", badge: nil),
    ].map { ($0.name, $0) })

    private func user(_ badges: [String], details: [UserBadgeDTO] = []) -> UserProfileDTO {
        UserProfileDTO(id: "user0001", displayName: "Mariana", badges: badges, badgesDetails: details)
    }

    @Test func sortsNewestFirstAndReadsUnlockDates() {
        let badges = user(
            ["TESTER", "THEME_CREATOR"],
            details: [
                UserBadgeDTO(badge: "TESTER", unlockedAt: "2024-08-12T10:00:00.000Z"),
                UserBadgeDTO(badge: "THEME_CREATOR", unlockedAt: "2025-01-09T18:30:00.000Z"),
            ]
        ).toBadges(catalogue: catalogue)

        #expect(badges.map(\.name) == ["THEME_CREATOR", "TESTER"])
        #expect(badges.first?.title == "First-Time Artist")
        #expect(badges.first?.imageUrl == "https://cdn.example/theme.webp")
        #expect(badges.last?.unlockedAt == 1_723_456_800_000)
    }

    @Test func skipsBadgesTheCatalogueCantShow() {
        let badges = user(["TESTER", "RETIRED_BADGE", "NO_ART", "TESTER"]).toBadges(catalogue: catalogue)

        #expect(badges.map(\.name) == ["TESTER"])
        // No badgesDetails entry: the date is unknown rather than wrong.
        #expect(badges.first?.unlockedAt == 0)
    }

    @Test func decodesTheLiveCatalogueShape() throws {
        let json = #"[{"name":"TESTER","title":"Guinea Pig","description":"Member of the testing team","badge":{"url":"https://cdn.losbroxas.org/badge_tester_cinza_618fbbc03c.png"}}]"#

        let decoded: [BadgeDTO] = try dto(json)

        #expect(decoded.first?.badge?.url.hasSuffix(".png") == true)
    }
}
