import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Debug states (`-HydraFakes YES -HydraRoute conversation`):
// - `-HydraChatScenario <long|images|empty|loading|error|notFriends|offline|typing|failed|noImages>`
//   swaps in a scripted conversation (ChatDebug.swift).
// - `-HydraOpen chat.<options|undo|block|report|picker|emoji|emojiAfterKeyboard|keyboardAfterEmoji|reply|leaving|
//   leavingInsecure|viewer|draft|tooLong|cooldown|composerImages|reactFailed|top|middle>` opens a state
//   that's behind a tap (`cooldown` and `reactFailed` with the `failed` scenario).

/// A direct conversation with a friend. Entry point the app target routes to: keep this
/// initializer's signature, `ios/App` calls it.
public struct ConversationScreen: View {
    @State private var model: ConversationViewModel

    public init(friendId: String, displayName: String, avatarURL: URL?, isCloudSubscriber: Bool, dependencies: HydraDependencies) {
        // The friend as the previous screen showed them; the friends list fills in the rest.
        let friend = UserSummary(id: friendId, displayName: displayName, avatarUrl: avatarURL?.absoluteString, isCloudSubscriber: isCloudSubscriber)
        var chat = dependencies.chat
        var friends = dependencies.friends
        #if DEBUG
        if let name = ChatScenario.requested, let scenario = ChatScenario.conversation(name, friendId: friendId) {
            chat = scenario.chat
            friends = scenario.friends
        }
        #endif
        _model = State(initialValue: ConversationViewModel(friend: friend, chat: chat, friends: friends))
    }

    init(model: ConversationViewModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        ConversationContent(model: model)
            .task { await model.start() }
    }
}

#if DEBUG
@MainActor private func conversationPreview(_ thread: ChatThread, typing: Bool = false, friends: [Friend] = FakeData.friends) -> some View {
    NavigationStack {
        ConversationScreen(model: ConversationViewModel(
            friend: FakeData.ana,
            chat: ScriptedChatRepository(thread: thread, typing: typing),
            friends: FakeFriendsRepository(friends: friends)
        ))
    }
}

#Preview("Long history") {
    conversationPreview(ChatThread(friendId: FakeData.ana.id, messages: ChatScenario.longHistory(), load: .loaded, hasMoreBefore: true, lastReadSeq: 35))
}

#Preview("Images") {
    conversationPreview(ChatThread(friendId: FakeData.ana.id, messages: ChatScenario.imageMessages(), load: .loaded))
}

#Preview("Typing") {
    conversationPreview(ChatThread(friendId: FakeData.ana.id, messages: ChatScenario.shortHistory(), load: .loaded, lastReadSeq: 3), typing: true)
}

#Preview("Not friends") {
    conversationPreview(ChatThread(friendId: FakeData.ana.id, messages: ChatScenario.shortHistory(), load: .loaded, canSend: false, lastReadSeq: 3), friends: [])
}

#Preview("Empty") {
    conversationPreview(ChatThread(friendId: FakeData.ana.id, load: .loaded))
}

#Preview("Load failed") {
    conversationPreview(ChatThread(friendId: FakeData.ana.id, load: .error))
}
#endif
