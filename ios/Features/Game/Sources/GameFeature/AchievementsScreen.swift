import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct AchievementsScreen: View {
    let gameId: String
    let dependencies: HydraDependencies

    public init(gameId: String, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Achievements")
    }
}
