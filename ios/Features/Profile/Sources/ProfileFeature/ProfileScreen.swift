import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct ProfileScreen: View {
    let userId: String
    let displayName: String?
    let avatarURL: URL?
    let isCloudSubscriber: Bool
    let souvenirId: String?
    let dependencies: HydraDependencies

    public init(userId: String, displayName: String?, avatarURL: URL?, isCloudSubscriber: Bool, souvenirId: String?, dependencies: HydraDependencies) {
        self.userId = userId
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.isCloudSubscriber = isCloudSubscriber
        self.souvenirId = souvenirId
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Profile")
    }
}
