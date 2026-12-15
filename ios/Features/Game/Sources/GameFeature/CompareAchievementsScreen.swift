import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct CompareAchievementsScreen: View {
    let gameId: String
    let userId: String
    let dependencies: HydraDependencies

    public init(gameId: String, userId: String, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.userId = userId
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("CompareAchievements")
    }
}
