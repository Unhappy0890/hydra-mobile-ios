import SwiftUI
import HydraData
import HydraModel
import HydraUI

// Debug states (`-HydraFakes YES -HydraRoute officialChat`):
// `-HydraChatScenario <officialLong|officialEmpty|officialLoading|officialError>` (ChatDebug.swift).

/// The Hydra team's announcements, read only. Entry point the app target routes to: keep this
/// initializer's signature, `ios/App` calls it.
public struct OfficialChatScreen: View {
    @State private var model: OfficialChatViewModel

    public init(dependencies: HydraDependencies) {
        var officialChat = dependencies.officialChat
        #if DEBUG
        if let name = ChatScenario.requested, let scenario = ChatScenario.official(name) { officialChat = scenario }
        #endif
        _model = State(initialValue: OfficialChatViewModel(officialChat: officialChat))
    }

    init(model: OfficialChatViewModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        OfficialChatContent(model: model)
            .task { await model.start() }
    }
}

#if DEBUG
@MainActor private func officialPreview(_ thread: ChatThread, openLoad: ChatThread.Load = .loaded) -> some View {
    NavigationStack {
        OfficialChatScreen(model: OfficialChatViewModel(officialChat: ScriptedOfficialChatRepository(thread: thread, openLoad: openLoad)))
    }
}

#Preview("Announcements") {
    officialPreview(ChatThread(friendId: OfficialChatRepositoryConstants.senderId, messages: ChatScenario.officialHistory(), load: .loaded, canSend: false, lastReadSeq: 3))
}

#Preview("Empty") {
    officialPreview(ChatThread(friendId: OfficialChatRepositoryConstants.senderId, load: .loaded, canSend: false))
}

#Preview("Load failed") {
    officialPreview(ChatThread(friendId: OfficialChatRepositoryConstants.senderId, load: .error, canSend: false), openLoad: .error)
}
#endif
