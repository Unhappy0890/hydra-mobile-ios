import Foundation
import Testing
import HydraData
import HydraModel
@testable import FriendsFeature

@MainActor
@Suite struct OfficialChatViewModelTests {
    @Test func opensOnceAndFollowsTheThread() async {
        let repository = ScriptedOfficialChatRepository(
            thread: ChatThread(friendId: OfficialChatRepositoryConstants.senderId, load: .idle, canSend: false)
        )
        let model = OfficialChatViewModel(officialChat: repository)
        #expect(model.thread.load == .idle)

        let task = Task { await model.start() }
        defer { task.cancel() }
        for _ in 0..<200 where model.thread.load != .loaded {
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(model.thread.load == .loaded)
    }

    @Test func markReadReachesTheRepository() {
        let repository = ScriptedOfficialChatRepository(thread: ChatThread(friendId: "HYDRAOFC", messages: ChatScenario.officialHistory(), load: .loaded))
        let model = OfficialChatViewModel(officialChat: repository)
        model.markRead()
        #expect(repository.markReadCount == 1)
        #expect(repository.currentThread.lastReadSeq == 4)
    }

    @Test func aFailedLoadCanBeRetried() async {
        let repository = ScriptedOfficialChatRepository(thread: ChatThread(friendId: "HYDRAOFC", load: .error), openLoad: .loaded)
        let model = OfficialChatViewModel(officialChat: repository)
        let task = Task { await model.start() }
        defer { task.cancel() }
        model.open()
        for _ in 0..<200 where model.thread.load != .loaded {
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(model.thread.load == .loaded)
    }
}
