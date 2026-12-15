import Foundation
import SwiftUI
import HydraData
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct ProfileFriendsScreen: View {
    let userId: String
    let displayName: String
    let total: Int
    let dependencies: HydraDependencies

    public init(userId: String, displayName: String, total: Int, dependencies: HydraDependencies) {
        self.userId = userId
        self.displayName = displayName
        self.total = total
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Friends")
    }
}
