import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// The Friends tab's root. Port of Android's `FriendsScreen` (feature/friends). Keep this
/// initializer's signature: `ios/App` calls it.
public struct FriendsScreen: View {
    @State private var model: FriendsViewModel
    @State private var recent: FriendsRecentModel

    public init(dependencies: HydraDependencies) {
        _model = State(initialValue: FriendsViewModel(
            friends: dependencies.friends,
            profile: dependencies.profile,
            networkMonitor: dependencies.networkMonitor,
            chat: dependencies.chat
        ))
        _recent = State(initialValue: FriendsRecentModel(
            chat: dependencies.chat,
            friends: dependencies.friends,
            officialChat: dependencies.officialChat
        ))
    }

    public var body: some View {
        FriendsContent(model: model, recent: recent)
            .task { await model.start() }
            .task { await recent.start() }
    }
}

#Preview("Friends") {
    NavigationStack { FriendsScreen(dependencies: .fake()) }
        .preferredColorScheme(.dark)
}

#Preview("Signed out") {
    NavigationStack { FriendsScreen(dependencies: .fake(signedIn: false)) }
        .environment(\.account, .signedOut)
        .preferredColorScheme(.dark)
}
