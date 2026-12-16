import Foundation
import Testing
@testable import HydraUI

@Suite struct LegalLinksTests {
    @Test func englishAndOtherLanguagesGetTheDefaultPages() {
        #expect(LegalLinks.privacyPolicy(locale: Locale(identifier: "en_US")).absoluteString == "https://legal.hydralauncher.gg/privacy-policy.html")
        #expect(LegalLinks.termsOfUse(locale: Locale(identifier: "es_ES")).absoluteString == "https://legal.hydralauncher.gg/terms-of-use.html")
    }

    @Test func portugueseGetsBrazilianPages() {
        #expect(LegalLinks.privacyPolicy(locale: Locale(identifier: "pt_BR")).absoluteString == "https://legal.hydralauncher.gg/pt-BR/privacy-policy.html")
        #expect(LegalLinks.termsOfUse(locale: Locale(identifier: "pt_PT")).absoluteString == "https://legal.hydralauncher.gg/pt-BR/terms-of-use.html")
    }
}

@Suite struct NavigationSettleGateTests {
    private let start = ContinuousClock.now

    /// Which of the pushes at these offsets (in ms) the gate lets through.
    private func allowed(_ offsets: [Int]) -> [Bool] {
        var gate = NavigationSettleGate(settleTime: .milliseconds(450))
        return offsets.map { gate.shouldPush(at: start + .milliseconds($0)) }
    }

    @Test func dropsASecondPushBeforeTheFirstSettles() {
        #expect(allowed([0, 100, 449, 450]) == [true, false, false, true])
    }

    @Test func droppedPushesDontExtendTheWait() {
        #expect(allowed([0, 400, 500]) == [true, false, true])
    }

    @Test func onlyGrowthKeepingTheStackIsAPush() {
        #expect(NavigationSettleGate.isPush(from: [1, 2], to: [1, 2, 3]))
        #expect(NavigationSettleGate.isPush(from: [Int](), to: [1]))
        #expect(!NavigationSettleGate.isPush(from: [1, 2], to: [1]))
        #expect(!NavigationSettleGate.isPush(from: [1, 2], to: [3, 4, 5]))
        #expect(!NavigationSettleGate.isPush(from: [1, 2], to: [1, 2]))
    }
}

@MainActor @Suite struct LaunchGuardTests {
    @Test func ignoresLaunchesWhileOneIsPending() {
        let guarded = LaunchGuard()
        var launches = 0
        guarded.launch(key: "picker") { launches += 1 }
        guarded.launch(key: "share") { launches += 1 }
        #expect(launches == 1)
        #expect(guarded.pending == AnyHashable("picker"))
        #expect(guarded.busy)
    }

    @Test func releaseFreesIt() {
        let guarded = LaunchGuard()
        guarded.launch {}
        guarded.release()
        #expect(!guarded.busy)
    }

    @Test func comingBackFromTheLaunchFreesIt() {
        let guarded = LaunchGuard()
        guarded.launch {}
        guarded.onPause()
        guarded.releaseIfNeverLeft()
        #expect(guarded.busy, "the app left, so the timeout leaves it to resume")
        guarded.onResume()
        #expect(!guarded.busy)
    }

    @Test func aLaunchThatNeverLeftTimesOut() {
        let guarded = LaunchGuard()
        guarded.launch {}
        guarded.onResume()
        #expect(guarded.busy, "resuming without having left changes nothing")
        guarded.releaseIfNeverLeft()
        #expect(!guarded.busy)
    }

    @Test func pausingWithNothingPendingDoesNothing() {
        let guarded = LaunchGuard()
        guarded.onPause()
        guarded.launch {}
        guarded.onResume()
        #expect(guarded.busy)
    }

    @Test func aThrowingLaunchFreesIt() {
        struct Failure: Error {}
        let guarded = LaunchGuard()
        #expect(throws: Failure.self) { try guarded.launch { throw Failure() } }
        #expect(!guarded.busy)
    }
}

@Suite struct TabReselectTests {
    @Test func nextCountsUp() {
        #expect(TabReselect().next() == TabReselect(count: 1))
        #expect(TabReselect().next().next() != TabReselect().next())
    }
}

/// The leading strip sideways content swipes leave to back (chat's swipe to reply, the profile's
/// tab swipe).
@Suite struct BackSwipeZoneTests {
    @Test func theLeadingTwentyPointsAreBacks() {
        #expect(BackSwipeZone.contains(x: 0, windowWidth: 402, rightToLeft: false))
        #expect(BackSwipeZone.contains(x: 10, windowWidth: 402, rightToLeft: false), "left of a friend's bubble, which starts at 12 pt")
        #expect(BackSwipeZone.contains(x: 20, windowWidth: 402, rightToLeft: false))
        #expect(!BackSwipeZone.contains(x: 24, windowWidth: 402, rightToLeft: false))
        #expect(!BackSwipeZone.contains(x: 395, windowWidth: 402, rightToLeft: false), "the trailing edge isn't back")
    }

    @Test func rightToLeftTheZoneIsOnTheRight() {
        #expect(BackSwipeZone.contains(x: 395, windowWidth: 402, rightToLeft: true))
        #expect(!BackSwipeZone.contains(x: 10, windowWidth: 402, rightToLeft: true))
    }
}
