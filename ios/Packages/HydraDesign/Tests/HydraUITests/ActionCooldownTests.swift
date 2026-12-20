import Testing
@testable import HydraUI

final class ManualClock {
    private let start = ContinuousClock.now
    var elapsed: Duration = .zero
    var now: ContinuousClock.Instant { start + elapsed }
}

@Suite struct ActionCooldownTests {
    private let clock = ManualClock()

    private func cooldown() -> ActionCooldown<String> {
        ActionCooldown { [clock] in clock.now }
    }

    @Test func tapsInsideTheWindowAreDropped() {
        let cooldown = cooldown()
        #expect(cooldown.start("like"))
        cooldown.finish("like")
        clock.elapsed = .milliseconds(100)
        #expect(!cooldown.start("like"))
        clock.elapsed = .milliseconds(499)
        #expect(!cooldown.start("like"))
    }

    @Test func aTapAfterTheWindowGoesThrough() {
        let cooldown = cooldown()
        #expect(cooldown.start("like"))
        cooldown.finish("like")
        clock.elapsed = .milliseconds(500)
        #expect(cooldown.start("like"))
    }

    @Test func aRequestLongerThanTheWindowKeepsBlockingUntilItFinishes() {
        let cooldown = cooldown()
        #expect(cooldown.start("like"))
        clock.elapsed = .seconds(2)
        #expect(!cooldown.start("like"))
        cooldown.finish("like")
        #expect(cooldown.start("like"))
    }

    @Test func differentButtonsDoNotBlockEachOther() {
        let cooldown = cooldown()
        #expect(cooldown.start("screenshot-like"))
        #expect(cooldown.start("comment-vote"))
        clock.elapsed = .milliseconds(100)
        cooldown.finish("screenshot-like")
        #expect(cooldown.start("other-screenshot-like"))
    }
}
