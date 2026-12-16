import Foundation
import Testing
import HydraData
import HydraModel
@testable import FriendsFeature

@MainActor
private func makeModel(
    friends: [Friend] = FakeData.friends,
    requests: [FriendRequest] = FakeData.friendRequests,
    conversations: [ChatConversation] = [],
    online: Bool = true
) -> (FriendsViewModel, FakeFriendsRepository, FakeNetworkMonitor) {
    let repo = FakeFriendsRepository(friends: friends, requests: requests)
    let network = FakeNetworkMonitor(online: online)
    let model = FriendsViewModel(friends: repo, profile: FakeProfileRepository(), networkMonitor: network, chat: FakeChatRepository())
    return (model, repo, network)
}

private func friend(_ name: String, _ presence: Presence, game: Bool = false) -> Friend {
    let user = UserSummary(id: "u-\(name.lowercased())", displayName: name, avatarUrl: nil, isCloudSubscriber: false)
    return Friend(
        user: user,
        presence: presence,
        currentGame: game ? CurrentGame(game: FakeData.summary(FakeData.hades), sessionMinutes: 5) : nil
    )
}

private func conversation(_ friend: Friend, unread: Int, at: Int64) -> ChatConversation {
    ChatConversation(friend: friend.user, lastMessage: nil, lastMessageAt: at, unreadCount: unread)
}

private let me = FakeData.profile(for: FakeData.me)

@Suite("FriendsViewModel state") @MainActor
struct FriendsStateTests {
    @Test func splitsOnlineAndOfflineAndPutsGamesFirst() {
        let list = [
            friend("Zed", .offline), friend("Amy", .offline), friend("Online", .online),
            friend("Gamer", .inGame, game: true), friend("Unknown", .unknown),
        ]
        let state = FriendsViewModel.makeState(friends: list, requests: [], me: me, conversations: [], query: "")
        #expect(state.online.map(\.user.displayName) == ["Gamer", "Online"])
        // Unknown presence counts as offline; offline sorts by name, ignoring case.
        #expect(state.offline.map(\.user.displayName) == ["Amy", "Unknown", "Zed"])
        #expect(state.totalFriends == 5)
        #expect(!state.isFiltering)
    }

    @Test func unreadFriendsComeFirstNewestMessageFirst() {
        let a = friend("Amy", .online), b = friend("Bob", .online), c = friend("Cy", .inGame, game: true)
        let d = friend("Dee", .offline), e = friend("Eve", .offline)
        let conversations = [
            conversation(b, unread: 1, at: 100), conversation(a, unread: 2, at: 200),
            conversation(e, unread: 3, at: 50), conversation(c, unread: 0, at: 900),
        ]
        let state = FriendsViewModel.makeState(friends: [a, b, c, d, e], requests: [], me: me, conversations: conversations, query: "")
        #expect(state.online.map(\.user.displayName) == ["Amy", "Bob", "Cy"])
        #expect(state.offline.map(\.user.displayName) == ["Eve", "Dee"])
        #expect(state.unread == [a.user.id: 2, b.user.id: 1, e.user.id: 3])
    }

    @Test func queryFiltersFriendsAndRequestsIgnoringCaseAndSpaces() {
        let state = FriendsViewModel.makeState(
            friends: FakeData.friends, requests: FakeData.friendRequests, me: me, conversations: [], query: "  ANA ")
        #expect(state.online.map(\.user.displayName) == ["Ana"])
        #expect(state.offline.isEmpty)
        #expect(state.received.isEmpty && state.sent.isEmpty)
        #expect(state.isFiltering)
        #expect(state.totalFriends == FakeData.friends.count)
    }

    @Test func splitsRequestsByDirection() {
        let sent = FriendRequest(id: "s", user: FakeData.bruno, direction: .sent, createdAt: 0)
        let state = FriendsViewModel.makeState(
            friends: [], requests: FakeData.friendRequests + [sent], me: me, conversations: [], query: "")
        #expect(state.received.map(\.id) == ["fr-1"])
        #expect(state.sent.map(\.id) == ["s"])
        #expect(state.hasRequests)
        #expect(!state.isEmpty)
    }

    @Test func searchIgnoresCaseButNotAccentsLikeKotlin() {
        let jose = friend("José", .online)
        func names(_ query: String) -> [String] {
            FriendsViewModel.makeState(friends: [jose], requests: [], me: me, conversations: [], query: query).online.map(\.user.displayName)
        }
        #expect(names("JOSÉ") == ["José"])
        #expect(names("jose").isEmpty)
        #expect(FriendsViewModel.nameMatches("Hydra", "hyd"))
        #expect(FriendsViewModel.nameMatches("Hydra", ""))
        #expect(!FriendsViewModel.nameMatches("Hydra", "x"))
    }

    @Test func emptyWithoutFriendsOrRequests() {
        let state = FriendsViewModel.makeState(friends: [], requests: [], me: me, conversations: [], query: "")
        #expect(state.isEmpty)
        #expect(state.myFriendCode == me.friendCode)
    }

    @Test func startsLoadingThenLoads() async {
        let (model, _, _) = makeModel()
        #expect(model.state == .loading)
        let task = Task { await model.start() }
        for _ in 0..<200 where model.state == .loading { await Task.yield() }
        #expect(model.state.success?.online.count == 2)
        model.onQueryChange("bru")
        #expect(model.state.success?.offline.map(\.user.displayName) == ["Bruno"])
        task.cancel()
    }

    /// A pushed chat or profile stops the tab's `.task`; coming back restarts it. The list must
    /// stay as it was (no spinner flash, so the scroll position survives) and stay live.
    @Test func comingBackKeepsTheListAndStaysLive() async {
        let repository = FakeFriendsRepository()
        let model = FriendsViewModel(
            friends: repository, profile: FakeProfileRepository(), networkMonitor: FakeNetworkMonitor(online: true), chat: FakeChatRepository()
        )
        let first = Task { await model.start() }
        for _ in 0..<200 where model.state == .loading { await Task.yield() }
        first.cancel()
        await first.value
        let shown = model.state
        let again = Task { await model.start() }
        #expect(model.state == shown)
        _ = try? await repository.undoFriendship(userId: FakeData.carla.id)
        for _ in 0..<200 where model.state.success?.online.count == 2 { await Task.yield() }
        #expect(model.state.success?.online.map(\.user.id) == [FakeData.ana.id])
        again.cancel()
    }
}

@Suite("FriendsViewModel actions") @MainActor
struct FriendsActionTests {
    private func nextEvent(_ model: FriendsViewModel) async -> FriendsEvent? {
        await model.actionTask?.value
        for await event in model.events.stream() { return event }
        return nil
    }

    @Test func acceptReportsAcceptedAndMakesAFriend() async {
        let (model, repo, _) = makeModel()
        model.acceptRequest("fr-1")
        #expect(await nextEvent(model) == .accepted)
        var friends: [Friend] = []
        for await list in repo.friends() { friends = list; break }
        #expect(friends.contains { $0.user.id == FakeData.stranger.id })
    }

    @Test func refuseCancelRemoveAndBlock() async {
        let (model, _, _) = makeModel()
        model.refuseRequest("fr-1")
        #expect(await nextEvent(model) == .refused)
        model.undoFriendship(FakeData.ana.id)
        #expect(await nextEvent(model) == .removed)
        model.blockUser(FakeData.bruno.id)
        #expect(await nextEvent(model) == .blocked)
    }

    /// SwiftUI cancels the screen's `.task` on every push or tab switch. With an `AsyncStream`
    /// that finished the events for good, so no toast showed after the first trip away.
    @Test func eventsStillArriveAfterTheScreenStopsListening() async {
        let (model, _, _) = makeModel()
        let screen = Task { for await _ in model.events.stream() {} }
        await Task.yield()
        screen.cancel()
        await screen.value
        model.acceptRequest("fr-1")
        #expect(await nextEvent(model) == .accepted)
        // And again, after a second listener came and went.
        let again = Task { for await _ in model.events.stream() {} }
        await Task.yield()
        again.cancel()
        await again.value
        model.undoFriendship(FakeData.ana.id)
        #expect(await nextEvent(model) == .removed)
    }

    @Test func eventsWaitForTheScreenInOrder() async {
        let (model, _, _) = makeModel(online: false)
        model.acceptRequest("fr-1")
        model.blockUser(FakeData.ana.id)
        #expect(model.events.hasPending)
        var events = model.events.stream().makeAsyncIterator()
        #expect(await events.next() == .offline)
        #expect(await events.next() == .offline)
    }

    @Test func aSecondActionWhileOneRunsIsDropped() async {
        let (model, _, _) = makeModel()
        model.acceptRequest("fr-1")
        model.refuseRequest("fr-1")
        model.blockUser(FakeData.ana.id)
        #expect(await nextEvent(model) == .accepted)
        #expect(!model.events.hasPending)
    }

    @Test func unknownRequestFails() async {
        let (model, _, _) = makeModel()
        model.cancelRequest("nope")
        #expect(await nextEvent(model) == .failed)
    }

    @Test func offlineSaysSoWithoutTrying() async {
        let (model, repo, _) = makeModel(online: false)
        model.undoFriendship(FakeData.ana.id)
        #expect(await nextEvent(model) == .offline)
        var friends: [Friend] = []
        for await list in repo.friends() { friends = list; break }
        #expect(friends.count == FakeData.friends.count)
    }
}

@Suite("FriendsViewModel add friend") @MainActor
struct AddFriendTests {
    private func code(of user: UserSummary) -> String { FakeData.profile(for: user).friendCode ?? "" }

    @Test func sanitizesToEightLettersAndDigitsKeepingCase() {
        #expect(FriendsViewModel.sanitizeFriendCode("ab-C d_12 3456789") == "abCd1234")
        #expect(FriendsViewModel.sanitizeFriendCode("") == "")
    }

    @Test func lookupWaitsForEightCharacters() async {
        let (model, _, _) = makeModel()
        model.onFriendCodeChange("ABC")
        #expect(model.addFriendState.code == "ABC")
        #expect(model.addFriendState.lookup == .idle)
        model.lookUpFriendCode()
        #expect(model.addFriendState.lookup == .idle)
    }

    @Test func unknownCodeIsNotFound() async {
        let (model, _, _) = makeModel()
        model.onFriendCodeChange("ZZZZZZZZ")
        await model.settleLookup()
        #expect(model.addFriendState.lookup == .notFound)
    }

    @Test func ownCodeIsSelf() async {
        // Ana is signed in here, so her code is your own.
        let model = FriendsViewModel(
            friends: FakeFriendsRepository(), profile: FakeProfileRepository(me: FakeData.ana),
            networkMonitor: FakeNetworkMonitor(), chat: FakeChatRepository())
        model.onFriendCodeChange(code(of: FakeData.ana))
        await model.settleLookup()
        #expect(model.addFriendState.lookup == .myself)
    }

    @Test func friendsAndPendingAreRecognised() async {
        let (model, _, _) = makeModel()
        model.onFriendCodeChange(code(of: FakeData.ana))
        await model.settleLookup()
        #expect(model.addFriendState.lookup == .found(user: FakeData.ana, relation: .friends))
        model.onFriendCodeChange(code(of: FakeData.stranger))
        await model.settleLookup()
        #expect(model.addFriendState.lookup == .found(user: FakeData.stranger, relation: .pending))
    }

    @Test func sendingARequestMarksItPending() async {
        let (model, _, _) = makeModel(requests: [])
        model.onFriendCodeChange(code(of: FakeData.stranger))
        await model.settleLookup()
        #expect(model.addFriendState.lookup == .found(user: FakeData.stranger, relation: .unrelated))
        model.sendFriendRequest()
        await model.actionTask?.value
        #expect(model.addFriendState.requestSent)
        #expect(model.addFriendState.lookup == .found(user: FakeData.stranger, relation: .pending))
    }

    @Test func sendingOfflineSaysSo() async {
        let (model, _, network) = makeModel(requests: [])
        model.onFriendCodeChange(code(of: FakeData.stranger))
        await model.settleLookup()
        network.setOnline(false)
        model.sendFriendRequest()
        for await event in model.events.stream() { #expect(event == .offline); break }
        #expect(!model.addFriendState.requestSent)
    }

    @Test func searchingShowsAtOnceAndAResetBeforeTheLookupRunsSticks() async {
        let (model, _, _) = makeModel()
        model.onFriendCodeChange(code(of: FakeData.ana))
        #expect(model.addFriendState.lookup == .searching)
        model.resetAddFriend()
        await model.settleLookup()
        #expect(model.addFriendState == AddFriendUiState())
    }

    @Test func aRequestThatLandsAfterTheSheetClosedLeavesItClosed() async {
        let (model, _, _) = makeModel(requests: [])
        model.onFriendCodeChange(code(of: FakeData.stranger))
        await model.settleLookup()
        model.sendFriendRequest()
        model.resetAddFriend()
        await model.actionTask?.value
        #expect(model.addFriendState == AddFriendUiState())
    }

    @Test func foundButtonsFollowAndroidPrecedence() {
        #expect(AddFriendSheet.actionTitle(requestSent: true, relation: .pending) == "Friend request sent")
        #expect(AddFriendSheet.actionTitle(requestSent: false, relation: .friends) == "Already friends")
        #expect(AddFriendSheet.actionTitle(requestSent: false, relation: .pending) == "Request pending")
        #expect(AddFriendSheet.actionTitle(requestSent: false, relation: .unrelated) == "Send request")
    }

    @Test func changingTheCodeClearsTheResultAndResetClearsEverything() async {
        let (model, _, _) = makeModel()
        model.onFriendCodeChange(code(of: FakeData.ana))
        await model.settleLookup()
        model.onFriendCodeChange("abc")
        #expect(model.addFriendState == AddFriendUiState(code: "abc"))
        model.resetAddFriend()
        #expect(model.addFriendState == AddFriendUiState())
    }
}

@Suite("Recent rows")
struct RecentRowsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }
    private let locale = Locale(identifier: "en_US")
    // Wednesday 2025-12-17 15:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_765_983_600)

    private func time(daysAgo: Double, hour: Double = 0) -> Int64 {
        Int64((now.timeIntervalSince1970 - daysAgo * 86_400 - hour * 3_600) * 1000)
    }

    @Test func listTimeFollowsAndroid() {
        func label(_ millis: Int64) -> String { recentListTime(millis, now: now, calendar: calendar, locale: locale, timeLocale: locale) }
        #expect(label(0) == "")
        #expect(label(time(daysAgo: 0, hour: 1)).contains("2:00"))
        #expect(label(time(daysAgo: 1)) == "Yesterday")
        #expect(label(time(daysAgo: 3)) == "Sun")
        #expect(label(time(daysAgo: 10)) == "Dec 7")
        #expect(label(time(daysAgo: 400)) == "Nov 12, 2024")
        // Dates follow the device's language, as Kotlin's `Locale.getDefault()` patterns do.
        #expect(recentListTime(time(daysAgo: 10), now: now, calendar: calendar) == recentListTime(time(daysAgo: 10), now: now, calendar: calendar, locale: DeviceLocale.current))
    }

    @Test func plurals() {
        #expect(chatImagesLabel(1) == "Image")
        #expect(chatImagesLabel(3) == "3 images")
        #expect(newMessagesLabel(1) == "1 new message")
        #expect(newMessagesLabel(4) == "4 new messages")
    }

    @Test func lowercaseFirstOnlyTouchesTheFirstLetter() {
        #expect(lowercaseFirst("Yesterday") == "yesterday")
        #expect(lowercaseFirst("5 minutes ago") == "5 minutes ago")
        #expect(lowercaseFirst("") == "")
    }

    @Test func confirmationCopyNamesTheUser() {
        let block = FriendConfirmation(type: .block, user: FakeData.ana)
        #expect(block.title == "Block Ana?")
        #expect(block.message.contains("They won't be able to see your profile"))
        let undo = FriendConfirmation(type: .undoFriendship, user: FakeData.ana)
        #expect(undo.title == "Undo friendship?")
        #expect(undo.confirmLabel == "Undo friendship")
    }

    @Test func confirmationOnlyShowsWhileThePersonIsStillAFriend() {
        let asked = FriendConfirmation(type: .block, user: FakeData.ana)
        #expect(asked.live(in: FakeData.friends) == asked)
        #expect(asked.live(in: FakeData.friends.filter { $0.user.id != FakeData.ana.id }) == nil)
        // Renamed meanwhile: the dialog names them as the list does now.
        var renamed = FakeData.friends
        renamed[0].user.displayName = "Ana B."
        #expect(asked.live(in: renamed)?.title == "Block Ana B.?")
    }
}

@Suite("Recent model") @MainActor
struct RecentModelTests {
    @Test func buildsRowsWithPresenceAndLeavesTheOfficialChatOut() async {
        let model = FriendsRecentModel(chat: FakeChatRepository(), friends: FakeFriendsRepository(), officialChat: FakeOfficialChatRepository())
        #expect(model.conversations == nil)
        let task = Task { await model.start() }
        for _ in 0..<200 where model.conversations == nil { await Task.yield() }
        let rows = model.conversations ?? []
        #expect(rows.count == 2)
        #expect(rows.first { $0.id == FakeData.ana.id }?.presence == .online)
        #expect(model.paging.firstPageLoaded)
        task.cancel()
    }

    @Test func comingBackKeepsTheRows() async {
        let model = FriendsRecentModel(chat: FakeChatRepository(), friends: FakeFriendsRepository(), officialChat: FakeOfficialChatRepository())
        let first = Task { await model.start() }
        for _ in 0..<200 where model.conversations == nil || model.official == nil { await Task.yield() }
        first.cancel()
        await first.value
        let rows = model.conversations
        let again = Task { await model.start() }
        #expect(model.conversations == rows)
        #expect(model.official != nil)
        again.cancel()
    }
}
