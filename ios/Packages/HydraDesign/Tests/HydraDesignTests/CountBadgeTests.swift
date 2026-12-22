import CoreGraphics
import Testing
@testable import HydraDesign

@MainActor @Suite struct CountBadgeTests {
    @Test func textKeepsItsDefaultSize() {
        #expect(CountBadge.cappedTextSize(11) == 11)
    }

    @Test func textGrowsUpToTheLargeTextScale() {
        #expect(CountBadge.cappedTextSize(13) == 13)
        #expect(abs(CountBadge.cappedTextSize(14.3) - 14.3) < 0.001)
    }

    @Test func textStopsGrowingPastTheLargeTextScale() {
        #expect(abs(CountBadge.cappedTextSize(17) - 14.3) < 0.001)
        #expect(abs(CountBadge.cappedTextSize(40) - 14.3) < 0.001)
    }

    @Test func pillKeepsAndroidsMinimumSide() {
        #expect(CountBadge.side == 18)
    }
}
