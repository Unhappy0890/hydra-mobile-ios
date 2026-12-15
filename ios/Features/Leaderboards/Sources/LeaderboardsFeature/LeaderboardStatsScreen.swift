import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct LeaderboardStatsScreen: View {
    let dependencies: HydraDependencies

    public init(dependencies: HydraDependencies) {
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Leaderboard stats")
    }
}
