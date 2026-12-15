import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct GameScreenshotsScreen: View {
    let gameId: String
    let title: String
    let mine: Bool
    let dependencies: HydraDependencies

    public init(gameId: String, title: String, mine: Bool, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.title = title
        self.mine = mine
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Gameshots")
    }
}
