import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct GameLeaderboardScreen: View {
    let gameId: String
    let title: String
    let period: String
    let scope: String
    let dependencies: HydraDependencies

    public init(gameId: String, title: String, period: String, scope: String, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.title = title
        self.period = period
        self.scope = scope
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("GameLeaderboard")
    }
}
