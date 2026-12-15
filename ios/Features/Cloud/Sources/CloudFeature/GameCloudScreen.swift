import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct GameCloudScreen: View {
    let gameId: String
    let title: String
    let recompilationSlug: String?
    let dependencies: HydraDependencies

    public init(gameId: String, title: String, recompilationSlug: String?, dependencies: HydraDependencies) {
        self.gameId = gameId
        self.title = title
        self.recompilationSlug = recompilationSlug
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("GameCloud")
    }
}
