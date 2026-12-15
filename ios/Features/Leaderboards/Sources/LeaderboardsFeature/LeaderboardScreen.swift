import Foundation
import SwiftUI
import HydraData
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct LeaderboardScreen: View {
    let period: String
    let scope: String
    let metricId: String
    let gameId: String?
    let title: String
    let coverURL: URL?
    let dependencies: HydraDependencies

    public init(period: String, scope: String, metricId: String, gameId: String?, title: String, coverURL: URL?, dependencies: HydraDependencies) {
        self.period = period
        self.scope = scope
        self.metricId = metricId
        self.gameId = gameId
        self.title = title
        self.coverURL = coverURL
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Leaderboard")
    }
}
