import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct ConversationScreen: View {
    let friendId: String
    let displayName: String
    let avatarURL: URL?
    let isCloudSubscriber: Bool
    let dependencies: HydraDependencies

    public init(friendId: String, displayName: String, avatarURL: URL?, isCloudSubscriber: Bool, dependencies: HydraDependencies) {
        self.friendId = friendId
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.isCloudSubscriber = isCloudSubscriber
        self.dependencies = dependencies
    }

    public var body: some View {
        FeaturePlaceholder("Conversation")
    }
}
