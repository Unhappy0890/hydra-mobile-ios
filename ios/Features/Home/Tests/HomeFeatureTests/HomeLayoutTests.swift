import SwiftUI
import Testing
import UIKit
import HydraData
import HydraModel
@testable import HomeFeature

/// Sizes of Home's cards across text sizes: Android's heights at the default size, taller (never
/// clipped) with large text.
@MainActor @Suite struct HomeLayoutTests {
    private func height(of view: some View, at size: DynamicTypeSize) -> CGFloat {
        let host = UIHostingController(rootView: view.dynamicTypeSize(size))
        return host.sizeThatFits(in: CGSize(width: 370, height: CGFloat.greatestFiniteMagnitude)).height
    }

    private var catalogueRow: some View {
        CatalogueRow(entry: CatalogueEntry(game: FakeData.witcher, inLibrary: false), loadStats: { _ in nil }, onClick: {}, onAdd: {})
    }

    private var friendCard: some View {
        let friend = Friend(user: FakeData.ana, presence: .inGame, currentGame: CurrentGame(game: FakeData.summary(FakeData.hades), sessionMinutes: 42))
        return FriendPlayingCard(friend: friend, width: 220, onClick: {})
    }

    @Test func catalogueCardsAre150PointsAndGrowWithLargeText() {
        #expect(abs(height(of: catalogueRow, at: .large) - 150) < 0.5)
        #expect(height(of: catalogueRow, at: .accessibility5) > 200)
    }

    @Test func friendCardsAre64PointsAndGrowWithLargeText() {
        #expect(abs(height(of: friendCard, at: .large) - 64) < 0.5)
        #expect(height(of: friendCard, at: .accessibility5) > 100)
    }
}
