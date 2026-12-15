import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct GameScreen: View {
    let gameId: String
    let fromSurprise: Bool
    let dependencies: HydraDependencies

    public init(gameId: String, fromSurprise: Bool, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.fromSurprise = fromSurprise
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Game")
    }
}
