import Foundation
import Testing
import HydraModel
import HydraData
@testable import HydraUI

@Suite struct LeaderboardTests {
    private let enUS = Locale(identifier: "en_US")

    @Test(arguments: [
        (0.0, "0 min"), (10.0, "1 min"), (29.0, "1 min"), (90.0, "2 min"), (150.0, "3 min"), (3_570.0, "60 min"),
        (7_170.0, "120 min"), (7_200.0, "2 h"), (9_000.0, "2.5 h"), (8_100.0, "2.2 h"), (35_999.0, "10 h"),
        (36_000.0, "10 h"), (55_800.0, "16 h"), (54_000.0, "15 h"), (3_600_000.0, "1,000 h"),
    ])
    func durations(seconds: Double, expected: String) {
        #expect(leaderboardValue(.duration, seconds, locale: enUS) == expected)
    }

    @Test func durationsFollowTheLocale() {
        #expect(leaderboardValue(.duration, 9_000, locale: Locale(identifier: "pt_BR")) == "2,5 h")
        // Android's `NumberFormat` default is the device's language.
        #expect(leaderboardValue(.duration, 9_000) == leaderboardValue(.duration, 9_000, locale: DeviceLocale.current))
    }

    @Test(arguments: [(1.0, "1 day"), (0.0, "0 days"), (1.5, "2 days"), (2.4, "2 days"), (30.0, "30 days")])
    func days(value: Double, expected: String) {
        #expect(leaderboardValue(.days, value, locale: enUS) == expected)
    }

    @Test(arguments: [(0.0, "0"), (999.0, "999"), (1_234.0, "1,234"), (2.5, "3"), (1_234_567.4, "1,234,567")])
    func counts(value: Double, expected: String) {
        #expect(leaderboardValue(.count, value, locale: enUS) == expected)
    }

    @Test func podiumMedals() {
        #expect(RankMedal.of(1) == .gold)
        #expect(RankMedal.of(2) == .silver)
        #expect(RankMedal.of(3) == .bronze)
        #expect(RankMedal.of(4) == nil)
        #expect(RankMedal.of(0) == nil)
        #expect(RankMedal.allCases.allSatisfy { $0.stops.count == 7 })
    }

    @Test func testedLevels() {
        #expect(TestedLevel.allCases.map(testedLevelLabel) == ["Platinum", "Gold", "Silver", "Bronze", "Untested"])
        #expect(TestedLevel.allCases.allSatisfy { testedMedalStops($0).count == 3 })
    }
}

@Suite struct MatureContentTests {
    private func preferences(alertDisabled: Bool) -> DisplayPreferences {
        var preferences = DisplayPreferences()
        preferences.disableMatureContentAlert = alertDisabled
        return preferences
    }

    @Test func adultOnlyContentAsksFirst() {
        #expect(isMatureContentBlocked(adultOnly: true, preferences: preferences(alertDisabled: false), revealed: false))
    }

    @Test func revealingOrTurningTheAlertOffShowsIt() {
        #expect(!isMatureContentBlocked(adultOnly: true, preferences: preferences(alertDisabled: false), revealed: true))
        #expect(!isMatureContentBlocked(adultOnly: true, preferences: preferences(alertDisabled: true), revealed: false))
        #expect(!isMatureContentBlocked(adultOnly: false, preferences: preferences(alertDisabled: false), revealed: false))
    }

    @Test func copy() {
        #expect(MatureCopy.gameMessage("Hades") == "Hades contains content that may not be suitable for all ages. Are you sure you want to continue?")
        #expect(MatureCopy.souvenirMessage(nil) == "Unknown game may contain content that is not suitable for all ages. Are you sure you want to view this souvenir?")
    }
}
