import Foundation
import Testing
import HydraData
import HydraModel
@testable import CloudFeature

private struct Boom: Error {}

@MainActor
private func next<T: Sendable>(_ stream: AsyncStream<T>) async -> T? {
    var iterator = stream.makeAsyncIterator()
    return await iterator.next()
}

@MainActor
private func settle(_ condition: () -> Bool) async {
    for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
}

private let witcher = FakeData.witcher.id

/// A repository whose every call can be made to fail.
private final class FailingCloud: CloudRepository, @unchecked Sendable {
    let inner = FakeCloudRepository()
    var failing = true
    var cloudActive: AsyncStream<Bool> { inner.cloudActive }
    var currentCloudActive: Bool { inner.currentCloudActive }
    var changes: AsyncStream<Void> { inner.changes }
    func cloudGames() async throws -> [CloudGame] { if failing { throw Boom() }; return try await inner.cloudGames() }
    func snapshot(gameId: String, recompilationSlug: String?) async throws -> CloudSnapshot? {
        if failing { throw Boom() }
        return try await inner.snapshot(gameId: gameId, recompilationSlug: recompilationSlug)
    }
    func deleteSnapshot(gameId: String, recompilationSlug: String?) async throws -> Bool { throw Boom() }
    func backups(gameId: String) async throws -> [CloudBackup] { if failing { throw Boom() }; return try await inner.backups(gameId: gameId) }
    func snapshotFiles(snapshotId: String) async throws -> [CloudSnapshotFile] { throw Boom() }
    func emulatorSaves(gameId: String) async throws -> [EmulatorSave] { try await inner.emulatorSaves(gameId: gameId) }
    func renameEmulatorSave(saveId: String, label: String) async throws -> Bool { try await inner.renameEmulatorSave(saveId: saveId, label: label) }
    func deleteEmulatorSave(saveId: String) async throws -> Bool { try await inner.deleteEmulatorSave(saveId: saveId) }
    func renameBackup(backupId: String, label: String) async throws -> Bool { try await inner.renameBackup(backupId: backupId, label: label) }
    func setBackupPinned(backupId: String, pinned: Bool) async throws -> CloudBackupResult { try await inner.setBackupPinned(backupId: backupId, pinned: pinned) }
    func deleteBackup(backupId: String) async throws -> CloudBackupResult { try await inner.deleteBackup(backupId: backupId) }
    func gift(giftId: String) async throws -> CloudGift { throw Boom() }
    func acceptGift(giftId: String) async throws -> Bool { throw Boom() }
}

/// The fake, with calls counted and the slow ones held until the test lets them go.
private final class GatedCloud: CloudRepository, @unchecked Sendable {
    let inner: FakeCloudRepository
    var gamesCalls = 0
    var snapshotCalls = 0
    var giftCalls = 0
    /// Holds `cloudGames()` while set.
    var gamesGate: AsyncStream<Void>?
    var acceptResult: Bool?
    var gate: AsyncStream<Void>?
    private var listeners: [AsyncStream<Void>.Continuation] = []

    init(_ inner: FakeCloudRepository = FakeCloudRepository()) {
        self.inner = inner
    }

    /// A change, heard only by whoever listens now (no replay, like Kotlin's SharedFlow).
    func sendChange() { for listener in listeners { listener.yield(()) } }

    private func wait(_ gate: AsyncStream<Void>?) async { if let gate { for await _ in gate { return } } }

    var cloudActive: AsyncStream<Bool> { inner.cloudActive }
    var currentCloudActive: Bool { inner.currentCloudActive }
    var changes: AsyncStream<Void> {
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self)
        listeners.append(continuation)
        return stream
    }
    func cloudGames() async throws -> [CloudGame] {
        gamesCalls += 1
        await wait(gamesGate)
        return try await inner.cloudGames()
    }
    func snapshot(gameId: String, recompilationSlug: String?) async throws -> CloudSnapshot? {
        snapshotCalls += 1
        return try await inner.snapshot(gameId: gameId, recompilationSlug: recompilationSlug)
    }
    func deleteSnapshot(gameId: String, recompilationSlug: String?) async throws -> Bool { try await inner.deleteSnapshot(gameId: gameId, recompilationSlug: recompilationSlug) }
    func backups(gameId: String) async throws -> [CloudBackup] { try await inner.backups(gameId: gameId) }
    func snapshotFiles(snapshotId: String) async throws -> [CloudSnapshotFile] {
        await wait(gate)
        return try await inner.snapshotFiles(snapshotId: snapshotId)
    }
    func emulatorSaves(gameId: String) async throws -> [EmulatorSave] { try await inner.emulatorSaves(gameId: gameId) }
    func renameEmulatorSave(saveId: String, label: String) async throws -> Bool { try await inner.renameEmulatorSave(saveId: saveId, label: label) }
    func deleteEmulatorSave(saveId: String) async throws -> Bool { try await inner.deleteEmulatorSave(saveId: saveId) }
    func renameBackup(backupId: String, label: String) async throws -> Bool { try await inner.renameBackup(backupId: backupId, label: label) }
    func setBackupPinned(backupId: String, pinned: Bool) async throws -> CloudBackupResult { try await inner.setBackupPinned(backupId: backupId, pinned: pinned) }
    func deleteBackup(backupId: String) async throws -> CloudBackupResult { try await inner.deleteBackup(backupId: backupId) }
    func gift(giftId: String) async throws -> CloudGift {
        giftCalls += 1
        await wait(gate)
        return try await inner.gift(giftId: giftId)
    }
    func acceptGift(giftId: String) async throws -> Bool {
        if let acceptResult { return acceptResult }
        return try await inner.acceptGift(giftId: giftId)
    }
}

/// Runs `start()` until the screen "leaves" (its `.task` is cancelled), like a pushed screen or a
/// tab switch does.
@MainActor
private func visit(_ start: @escaping @MainActor () async -> Void, until condition: () -> Bool) async {
    let task = Task { await start() }
    await settle(condition)
    task.cancel()
    await task.value
}

@Suite struct CloudLoadTests {
    @Test func quietFailureKeepsWhatIsShown() {
        let shown = CloudLoad.ready([1])
        #expect(CloudLoad<[Int]>.failed.orKept(shown, quietly: true) == shown)
        #expect(CloudLoad<[Int]>.failed.orKept(shown, quietly: false) == .failed)
        #expect(CloudLoad<[Int]>.failed.orKept(.loading, quietly: true) == .failed)
        #expect(CloudLoad.ready([2]).orKept(shown, quietly: true) == .ready([2]))
    }

    @Test func loadTurnsFailureIntoFailed() async throws {
        let failed: CloudLoad<Int> = try await cloudLoad { throw Boom() }
        #expect(failed == .failed)
        let ready = try await cloudLoad { 3 }
        #expect(ready == .ready(3))
    }
}

@Suite struct CloudFormatTests {
    @Test func subscriptionLines() {
        let renewing = CloudSubscription(expiresAt: 1_800_000_000_000, active: true, renewing: true)
        #expect(CloudFormat.subscriptionLine(renewing)?.hasPrefix("Renews on ") == true)
        #expect(CloudFormat.subscriptionLine(CloudSubscription(expiresAt: 1, active: true, renewing: false))?.hasPrefix("Active until ") == true)
        #expect(CloudFormat.subscriptionLine(CloudSubscription(expiresAt: 1, active: false, renewing: false))?.hasPrefix("Expired on ") == true)
        #expect(CloudFormat.subscriptionLine(nil) == nil)
    }

    @Test func plurals() {
        let us = Locale(identifier: "en_US")
        #expect(CloudFormat.bytes(0, locale: us) == "0 B")
        #expect(CloudFormat.bytes(512, locale: us) == "512 B")
        #expect(CloudFormat.bytes(950, locale: us) == "0.95 kB")
        #expect(CloudFormat.bytes(1_000, locale: us) == "1.0 kB")
        #expect(CloudFormat.bytes(4_200_000, locale: us) == "4.2 MB")
        #expect(CloudFormat.bytes(12_300_000, locale: us) == "12 MB")
        #expect(CloudFormat.bytes(250_000_000, locale: us) == "250 MB")
        #expect(CloudFormat.bytes(4_200_000, locale: Locale(identifier: "pt_BR")) == "4,2 MB")
        #expect(CloudFormat.files(1) == "1 file")
        #expect(CloudFormat.files(2) == "2 files")
        #expect(CloudFormat.gamesWithSaves(1) == "game with saves")
        #expect(CloudFormat.gamesWithSaves(0) == "games with saves")
        #expect(CloudFormat.giftTitle(months: 1) == "You received 1 month of Hydra Cloud")
        #expect(CloudFormat.giftTitle(months: 3) == "You received 3 months of Hydra Cloud")
    }

    @Test func variantsAndTotals() {
        #expect(CloudFormat.variantLabel(.default) == "Default")
        #expect(CloudFormat.variantLabel(.steamAccount(lastDigits: "1234")) == "Steam ••••1234")
        #expect(CloudFormat.variantLabel(.profile(lastDigits: "99")) == "Profile ••••99")
        let games = [
            CloudGame(gameId: "a", title: "A", iconUrl: nil, recompilationSlug: nil,
                      snapshot: CloudSnapshotSummary(fileCount: 1, sizeBytes: 10, updatedAt: 0, hostname: nil),
                      backups: CloudBackupsSummary(count: 1, sizeBytes: 5)),
            CloudGame(gameId: "b", title: "B", iconUrl: nil, recompilationSlug: nil, snapshot: nil, backups: nil),
        ]
        #expect(CloudFormat.totalSize(games) == 15)
    }
}

@MainActor
@Suite struct CloudSavesViewModelTests {
    @Test func loadsGamesWhenActive() async {
        let model = CloudSavesViewModel(repository: FakeCloudRepository(), settings: FakeSettingsRepository())
        let task = Task { await model.start() }
        await settle { model.state.games.isReady }
        #expect(model.state.games.value?.count == 1)
        #expect(model.state.subscription?.active == true)
        task.cancel()
    }

    @Test func staysIdleWhenInactive() async {
        let model = CloudSavesViewModel(repository: FakeCloudRepository(active: false), settings: FakeSettingsRepository())
        let task = Task { await model.start() }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.state.active == false)
        #expect(model.state.games.isLoading)
        task.cancel()
    }

    @Test func failureShowsFailedAndQuietFailureKeepsGames() async {
        let cloud = FailingCloud()
        cloud.failing = false
        let model = CloudSavesViewModel(repository: cloud, settings: FakeSettingsRepository())
        let task = Task { await model.start() }
        await settle { model.state.games.isReady }
        cloud.failing = true
        model.refresh(quietly: true)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.state.games.isReady)
        model.refresh()
        await settle { model.state.games.isFailed }
        #expect(model.state.games.isFailed)
        task.cancel()
    }

    /// Back from a game's page: the list stays (no skeleton) while it catches up on a change
    /// made meanwhile.
    @Test func comingBackKeepsTheListAndCatchesUp() async {
        let cloud = GatedCloud()
        let model = CloudSavesViewModel(repository: cloud, settings: FakeSettingsRepository())
        await visit({ await model.start() }, until: { model.state.games.isReady })
        #expect(cloud.gamesCalls == 1)
        cloud.sendChange()
        let (gate, release) = AsyncStream<Void>.makeStream()
        cloud.gamesGate = gate
        let task = Task { await model.start() }
        await settle { cloud.gamesCalls == 2 }
        #expect(cloud.gamesCalls == 2)
        #expect(model.state.games.isReady)
        release.yield()
        try? await Task.sleep(for: .milliseconds(30))
        #expect(model.state.games.isReady)
        #expect(cloud.gamesCalls == 2)
        task.cancel()
    }

    @Test func refreshFailuresReachTheScreenAfterItCameBack() async throws {
        let model = CloudSavesViewModel(repository: FailingCloud(), settings: FakeSettingsRepository())
        let left = Task { for await _ in model.refreshFailures() {} }
        try await Task.sleep(for: .milliseconds(20))
        left.cancel()
        await left.value
        await model.pullToRefresh()
        #expect(await next(model.refreshFailures()) != nil)
    }

    @Test func pullToRefreshFailureIsReported() async {
        let cloud = FailingCloud()
        let model = CloudSavesViewModel(repository: cloud, settings: FakeSettingsRepository())
        await model.pullToRefresh()
        #expect(await next(model.refreshFailures()) != nil)
        #expect(!model.refreshing)
    }
}

@MainActor
@Suite struct GameCloudViewModelTests {
    private func model(_ gameId: String = witcher, slug: String? = nil, cloud: any CloudRepository = FakeCloudRepository()) -> GameCloudViewModel {
        GameCloudViewModel(gameId: gameId, title: "Game", recompilationSlug: slug, repository: cloud, settings: FakeSettingsRepository())
    }

    @Test func backupsShownForSteamAndLaunchboxOnly() {
        #expect(model("steam:1").state.showsBackups)
        #expect(model("launchbox:1").state.showsBackups)
        #expect(!model("epic:1").state.showsBackups)
        #expect(!model("steam:1", slug: "recomp").state.showsBackups)
    }

    @Test func loadsSnapshotAndBackups() async {
        let model = model()
        let task = Task { await model.start() }
        await settle { model.state.backups.isReady && model.state.snapshot.isReady }
        #expect(model.state.snapshot.value??.id == "snap-1")
        #expect(model.state.backups.value?.count == 2)
        await settle { model.state.games.isReady }
        #expect(model.state.games.isReady)
        task.cancel()
    }

    @Test func pinningSortsPinnedFirstAndReportsTheLimit() async {
        let model = model()
        let task = Task { await model.start() }
        await settle { model.state.backups.isReady }
        let second = model.state.backups.value![1]
        model.setPinned(second, pinned: true)
        #expect(await next(model.events()) == .backupPinned)
        #expect(model.state.backups.value?.allSatisfy(\.isPinned) == true)
        let first = model.state.backups.value![0]
        model.setPinned(first, pinned: false)
        #expect(await next(model.events()) == .backupUnpinned)
        #expect(model.state.backups.value?.first?.isPinned == true)
        task.cancel()
    }

    @Test func pinLimit() async {
        let backups = (1...4).map { CloudBackup(id: "b\($0)", label: nil, sizeBytes: 1, hostname: nil, downloadOptionTitle: nil, createdAt: Int64($0), isPinned: $0 < 4) }
        let cloud = FakeCloudRepository(backups: [witcher: backups])
        let model = model(cloud: cloud)
        let task = Task { await model.start() }
        await settle { model.state.backups.isReady }
        model.setPinned(model.state.backups.value!.first { !$0.isPinned }!, pinned: true)
        #expect(await next(model.events()) == .pinLimitReached)
        task.cancel()
    }

    @Test func deletingAPinnedBackupIsRefused() async {
        let model = model()
        let task = Task { await model.start() }
        await settle { model.state.backups.isReady }
        let pinned = model.state.backups.value!.first { $0.isPinned }!
        model.delete(pinned)
        #expect(await next(model.events()) == .pinnedCannotBeDeleted)
        #expect(model.state.backups.value?.count == 2)
        let loose = model.state.backups.value!.first { !$0.isPinned }!
        model.delete(loose)
        #expect(await next(model.events()) == .backupDeleted)
        #expect(model.state.backups.value?.count == 1)
        task.cancel()
    }

    @Test func renameTrimsTheLabel() async {
        let model = model()
        let task = Task { await model.start() }
        await settle { model.state.backups.isReady }
        let backup = model.state.backups.value![1]
        model.rename(backup, label: "  Boss fight ")
        #expect(await next(model.events()) == .backupRenamed)
        #expect(model.state.backups.value?.first { $0.id == backup.id }?.label == "Boss fight")
        task.cancel()
    }

    @Test func deleteSnapshotClearsIt() async {
        let model = model()
        let task = Task { await model.start() }
        await settle { model.state.snapshot.isReady }
        model.deleteSnapshot()
        #expect(await next(model.events()) == .snapshotDeleted)
        #expect(model.state.snapshot == .ready(nil))
        #expect(!model.state.busy)
        task.cancel()
    }

    @Test func repositoryErrorsBecomeFailureEvents() async {
        let model = model(cloud: FailingCloud())
        model.deleteSnapshot()
        #expect(await next(model.events()) == .snapshotDeleteFailed)
        model.showFiles(snapshotId: "x")
        await settle { model.state.files?.isFailed == true }
        #expect(model.state.files?.isFailed == true)
        model.hideFiles()
        #expect(model.state.files == nil)
    }

    @Test func emulatorSaves() async {
        let model = model(FakeData.classic.id)
        let task = Task { await model.start() }
        await settle { model.state.emulatorSaves.value?.isEmpty == false }
        let save = model.state.emulatorSaves.value![0]
        model.renameEmulatorSave(save, label: " Slot A ")
        #expect(await next(model.events()) == .emulatorSaveRenamed)
        #expect(model.state.emulatorSaves.value?[0].name == "Slot A")
        model.deleteEmulatorSave(save)
        #expect(await next(model.events()) == .emulatorSaveDeleted)
        #expect(model.state.emulatorSaves.value?.isEmpty == true)
        task.cancel()
    }

    @Test func eventsReachTheScreenAfterItCameBack() async throws {
        let model = model()
        await visit({ await model.start() }, until: { model.state.snapshot.isReady })
        let left = Task { for await _ in model.events() {} }
        try await Task.sleep(for: .milliseconds(20))
        left.cancel()
        await left.value
        model.deleteSnapshot()
        await settle { !model.state.busy }
        #expect(await next(model.events()) == .snapshotDeleted)
    }

    @Test func comingBackDoesNotBlankTheSections() async {
        let cloud = GatedCloud()
        let model = model(cloud: cloud)
        await visit({ await model.start() }, until: { model.state.snapshot.isReady && model.state.games.isReady })
        #expect(cloud.snapshotCalls == 1)
        let task = Task { await model.start() }
        await settle { cloud.gamesCalls == 2 }
        try? await Task.sleep(for: .milliseconds(30))
        // Only the summary reloads, as Android's `changes` → `loadGames()`; the sections stay.
        #expect(cloud.snapshotCalls == 1)
        #expect(model.state.snapshot.isReady && model.state.backups.isReady)
        task.cancel()
    }

    @Test func leavingBeforeTheLoadFinishedLoadsAgain() async {
        let cloud = GatedCloud()
        let (gate, _) = AsyncStream<Void>.makeStream()
        cloud.gamesGate = gate
        let model = CloudSavesViewModel(repository: cloud, settings: FakeSettingsRepository())
        await visit({ await model.start() }, until: { cloud.gamesCalls == 1 })
        cloud.gamesGate = nil
        let task = Task { await model.start() }
        await settle { model.state.games.isReady }
        #expect(model.state.games.isReady)
        task.cancel()
    }

    @Test func closingTheFilesSheetDropsALateResult() async {
        let cloud = GatedCloud()
        let (gate, release) = AsyncStream<Void>.makeStream()
        cloud.gate = gate
        let model = model(cloud: cloud)
        model.showFiles(snapshotId: "snap-1")
        #expect(model.state.files?.isLoading == true)
        try? await Task.sleep(for: .milliseconds(20))
        model.hideFiles()
        release.yield()
        try? await Task.sleep(for: .milliseconds(30))
        #expect(model.state.files == nil)
    }

    @Test func filesGroupByRootInOrder() {
        func file(_ variant: SnapshotVariant, _ root: String, _ path: String) -> CloudSnapshotFile {
            CloudSnapshotFile(variant: variant, rawPath: root, relativePath: path, sizeBytes: 1, modifiedAt: nil)
        }
        let roots = SnapshotFilesSheet.roots([
            file(.default, "R1", "b.sav"), file(.profile(lastDigits: "1"), "R2", "x"), file(.default, "R1", "A.sav"),
        ])
        #expect(roots.map(\.rawPath) == ["R1", "R2"])
        #expect(roots[0].files.map(\.relativePath) == ["A.sav", "b.sav"])
    }
}

@MainActor
@Suite struct CloudGiftViewModelTests {
    @Test func acceptsAGift() async {
        let model = CloudGiftViewModel(giftId: "gift-1", repository: FakeCloudRepository(), openGifts: OpenCloudGifts())
        await model.load()
        #expect(model.state.gift.value?.pendingAcceptance == true)
        model.accept()
        #expect(model.state.accepting)
        #expect(await next(model.events()) == .accepted)
        #expect(!model.state.accepting)
    }

    @Test func missingGiftFailsAndFailedAcceptReports() async {
        let model = CloudGiftViewModel(giftId: "nope", repository: FailingCloud(), openGifts: OpenCloudGifts())
        await model.load()
        #expect(model.state.gift.isFailed)
        model.accept()
        #expect(await next(model.events()) == .acceptFailed)
    }

    @Test func loadsOnceAndReportsAfterComingBack() async throws {
        let cloud = GatedCloud()
        let model = CloudGiftViewModel(giftId: "gift-1", repository: cloud, openGifts: OpenCloudGifts())
        await model.start()
        await model.start()
        #expect(cloud.giftCalls == 1)
        // Back from the buyer's profile: the accept still pops the screen and says so.
        let left = Task { for await _ in model.events() {} }
        try await Task.sleep(for: .milliseconds(20))
        left.cancel()
        await left.value
        model.accept()
        await settle { !model.state.accepting }
        #expect(await next(model.events()) == .accepted)
    }

    @Test func openGiftsAreTracked() {
        let open = OpenCloudGifts()
        let model = CloudGiftViewModel(giftId: "g", repository: FakeCloudRepository(), openGifts: open)
        model.opened()
        #expect(open.ids == ["g"])
        model.closed()
        #expect(open.ids.isEmpty)
    }
}

@MainActor
@Suite struct CloudGiftPromptViewModelTests {
    private func notification(_ giftId: String?) -> HydraNotification {
        HydraNotification(id: "n-\(giftId ?? "x")", kind: .cloudGiftReceived(buyerName: "Ana", months: 3, giftId: giftId), pictureUrl: nil, isRead: false, createdAt: 0)
    }

    private func model(giftIds: [String?], open: OpenCloudGifts = OpenCloudGifts(), cloud: FakeCloudRepository = FakeCloudRepository(), signedIn: Bool = true) -> CloudGiftPromptViewModel {
        CloudGiftPromptViewModel(
            cloud: cloud, notifications: FakeNotificationsRepository(notifications: giftIds.map(notification)),
            session: FakeSessionRepository(signedIn: signedIn), openGifts: open
        )
    }

    @Test func offersAPendingGiftAndDismissalSticks() async {
        let model = model(giftIds: ["gift-1"])
        let task = Task { await model.start() }
        await settle { model.gift != nil }
        #expect(model.gift?.id == "gift-1")
        model.dismiss()
        #expect(model.gift == nil)
        model.check()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.gift == nil)
        task.cancel()
    }

    @Test func skipsGiftsWhoseScreenIsOpen() async {
        let open = OpenCloudGifts()
        open.open("gift-1")
        let model = model(giftIds: ["gift-1"], open: open)
        let task = Task { await model.start() }
        try? await Task.sleep(for: .milliseconds(80))
        #expect(model.gift == nil)
        task.cancel()
    }

    @Test func staysQuietWhenSignedOutOrNothingWasGifted() async {
        let signedOut = model(giftIds: ["gift-1"], signedIn: false)
        let none = model(giftIds: [nil])
        let first = Task { await signedOut.start() }
        let second = Task { await none.start() }
        try? await Task.sleep(for: .milliseconds(80))
        #expect(signedOut.gift == nil)
        #expect(none.gift == nil)
        first.cancel()
        second.cancel()
    }

    @Test func signingOutDuringACheckShowsNothing() async {
        let cloud = GatedCloud()
        let (gate, release) = AsyncStream<Void>.makeStream()
        cloud.gate = gate
        let session = FakeSessionRepository(signedIn: true)
        let model = CloudGiftPromptViewModel(
            cloud: cloud, notifications: FakeNotificationsRepository(notifications: [notification("gift-1")]),
            session: session, openGifts: OpenCloudGifts()
        )
        let task = Task { await model.start() }
        await settle { cloud.giftCalls == 1 }
        await session.signOut()
        try? await Task.sleep(for: .milliseconds(20))
        release.yield()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.gift == nil)
        task.cancel()
    }

    @Test func failedAcceptKeepsThePromptAndSaysSo() async {
        let cloud = GatedCloud()
        cloud.acceptResult = false
        let model = CloudGiftPromptViewModel(
            cloud: cloud, notifications: FakeNotificationsRepository(notifications: [notification("gift-1")]),
            session: FakeSessionRepository(signedIn: true), openGifts: OpenCloudGifts()
        )
        let task = Task { await model.start() }
        await settle { model.gift != nil }
        model.accept()
        #expect(await next(model.events()) == .acceptFailed)
        #expect(model.gift?.id == "gift-1")
        #expect(model.acceptFailed)
        model.dismiss()
        #expect(!model.acceptFailed)
        task.cancel()
    }

    @Test func acceptingClearsThePrompt() async {
        let model = model(giftIds: ["gift-1"])
        let task = Task { await model.start() }
        await settle { model.gift != nil }
        model.accept()
        #expect(await next(model.events()) == .accepted)
        #expect(model.gift == nil)
        task.cancel()
    }
}
