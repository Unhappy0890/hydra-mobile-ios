import Testing
@testable import HydraModel

@Suite struct AppIconTests {
    private let open: [AppIcon] = [.default, .hydra, .graphite, .bone, .christmas]
    private let cloud: [AppIcon] = [.cloud, .cloudTeal, .cloudDesktop]

    @Test func everyoneCanUseTheOpenIcons() {
        for icon in open { #expect(icon.isAvailable(cloudMember: false, badges: []), "\(icon)") }
    }

    @Test func cloudIconsNeedAMembershipAndNothingElse() {
        for icon in cloud {
            #expect(!icon.isAvailable(cloudMember: false, badges: ["TESTER_NEO", "HYDRA_2026_RECAP"]), "\(icon)")
            #expect(icon.isAvailable(cloudMember: true, badges: []), "\(icon)")
        }
    }

    @Test func badgeIconsNeedTheirOwnBadgeNotAMembership() {
        #expect(!AppIcon.neo.isAvailable(cloudMember: true, badges: ["HYDRA_2026_RECAP"]))
        #expect(AppIcon.neo.isAvailable(cloudMember: false, badges: ["TESTER_NEO"]))
        #expect(!AppIcon.recap2026.isAvailable(cloudMember: true, badges: ["TESTER_NEO"]))
        #expect(AppIcon.recap2026.isAvailable(cloudMember: false, badges: ["HYDRA_2026_RECAP"]))
    }

    @Test func pickerOrder() {
        #expect(
            AppIcon.allCases.map(\.rawValue)
                == ["Default", "Hydra", "Graphite", "Bone", "Christmas", "Cloud", "CloudTeal", "CloudDesktop", "Neo", "Recap2026"]
        )
    }

    @Test func signingOutFallsBackFromEveryGatedIcon() {
        for icon in AppIcon.allCases {
            let expected = open.contains(icon) ? icon : .default
            #expect(icon.keptFor(signedIn: false, cloudMember: nil, badges: nil) == expected, "\(icon)")
        }
    }

    @Test func endedMembershipFallsBackFromCloudIconsOnly() {
        for icon in cloud { #expect(icon.keptFor(signedIn: true, cloudMember: false, badges: nil) == .default, "\(icon)") }
        #expect(AppIcon.neo.keptFor(signedIn: true, cloudMember: false, badges: ["TESTER_NEO"]) == .neo)
        #expect(AppIcon.christmas.keptFor(signedIn: true, cloudMember: false, badges: []) == .christmas)
    }

    @Test func missingBadgeFallsBack() {
        #expect(AppIcon.neo.keptFor(signedIn: true, cloudMember: true, badges: ["HYDRA_2026_RECAP"]) == .default)
        #expect(AppIcon.recap2026.keptFor(signedIn: true, cloudMember: true, badges: []) == .default)
        #expect(AppIcon.recap2026.keptFor(signedIn: true, cloudMember: nil, badges: ["HYDRA_2026_RECAP"]) == .recap2026)
    }

    @Test func unconfirmedStatusKeepsTheIcon() {
        for icon in cloud { #expect(icon.keptFor(signedIn: true, cloudMember: nil, badges: []) == icon, "\(icon)") }
        #expect(AppIcon.neo.keptFor(signedIn: true, cloudMember: false, badges: nil) == .neo)
    }
}
