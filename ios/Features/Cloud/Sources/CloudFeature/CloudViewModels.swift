import Foundation
import HydraData
import HydraModel

// MARK: - Cloud saves overview

struct CloudSavesUiState: Equatable {
    var active: Bool
    var games: CloudLoad<[CloudGame]> = .loading
    var subscription: CloudSubscription?
}

@MainActor @Observable
final class CloudSavesViewModel {
    private(set) var state: CloudSavesUiState
    private(set) var refreshing = false
    /// Fires once when a pull to refresh couldn't load the games.
    let refreshFailures: AsyncStream<Void>

    private let repository: any CloudRepository
    private let settings: any SettingsRepository
    private let refreshFailureSink: AsyncStream<Void>.Continuation
    private var refreshJob: Task<Void, Never>?
    private var isRefreshJobRunning = false

    init(repository: any CloudRepository, settings: any SettingsRepository) {
        self.repository = repository
        self.settings = settings
        state = CloudSavesUiState(active: repository.currentCloudActive)
        (refreshFailures, refreshFailureSink) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    /// Observes the subscription, whether Hydra Cloud is active, and changes to the saves.
    func start() async {
        defer { refreshJob?.cancel() }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [settings] in
                for await value in settings.settings() {
                    await self.setSubscription(value.cloud)
                }
            }
            group.addTask { [repository] in
                for await active in repository.cloudActive {
                    await self.setActive(active)
                }
            }
            group.addTask { [repository] in
                for await _ in repository.changes {
                    await self.refreshIfActive()
                }
            }
        }
    }

    private func setSubscription(_ cloud: CloudSubscription?) {
        if state.subscription != cloud { state.subscription = cloud }
    }

    private func setActive(_ active: Bool) {
        state.active = active
        if active { refresh() }
    }

    private func refreshIfActive() {
        if state.active { refresh(quietly: true) }
    }

    /// Pull to refresh: resolves when the reload is done.
    func pullToRefresh() async {
        guard !refreshing, !isRefreshJobRunning else { return }
        refreshing = true
        refresh(quietly: true)
        await refreshJob?.value
        refreshing = false
    }

    func refresh(quietly: Bool = false) {
        refreshJob?.cancel()
        refreshJob = Task { [weak self] in
            guard let self else { return }
            isRefreshJobRunning = true
            defer { isRefreshJobRunning = false }
            if !quietly || !state.games.isReady { state.games = .loading }
            guard let games = try? await cloudLoad({ try await repository.cloudGames() }) else { return }
            state.games = games.orKept(state.games, quietly: quietly)
            if games.isFailed && refreshing { refreshFailureSink.yield(()) }
        }
    }
}

// MARK: - A game's cloud saves

struct GameCloudUiState: Equatable {
    var title: String
    var active: Bool
    var showsBackups: Bool
    var snapshot: CloudLoad<CloudSnapshot?> = .loading
    var backups: CloudLoad<[CloudBackup]> = .loading
    var emulatorSaves: CloudLoad<[EmulatorSave]> = .ready([])
    var files: CloudLoad<[CloudSnapshotFile]>?
    var busy = false
    var games: CloudLoad<[CloudGame]> = .loading
    var subscription: CloudSubscription?
}

enum GameCloudEvent: Sendable, CaseIterable {
    case snapshotDeleted
    case snapshotDeleteFailed
    case backupRenamed
    case backupPinned
    case backupUnpinned
    case backupDeleted
    case emulatorSaveRenamed
    case emulatorSaveDeleted
    case pinLimitReached
    case pinnedCannotBeDeleted
    case actionFailed
    case refreshFailed

    var message: String {
        switch self {
        case .snapshotDeleted: "Cloud copy deleted"
        case .snapshotDeleteFailed: "Couldn't delete the cloud copy"
        case .backupRenamed: "Backup renamed"
        case .backupPinned: "Backup pinned"
        case .backupUnpinned: "Backup unpinned"
        case .backupDeleted: "Backup deleted"
        case .emulatorSaveRenamed: "Cloud save renamed"
        case .emulatorSaveDeleted: "Cloud save deleted"
        case .pinLimitReached: "Leave at least one free slot for automatic backups"
        case .pinnedCannotBeDeleted: "Unpin the backup before deleting it"
        case .actionFailed: "Something went wrong. Try again."
        case .refreshFailed: "Couldn't load your cloud saves"
        }
    }

    var isFailure: Bool {
        switch self {
        case .snapshotDeleteFailed, .pinLimitReached, .pinnedCannotBeDeleted, .actionFailed, .refreshFailed: true
        default: false
        }
    }
}

@MainActor @Observable
final class GameCloudViewModel {
    private(set) var state: GameCloudUiState
    private(set) var refreshing = false
    let events: AsyncStream<GameCloudEvent>

    private let gameId: String
    private let recompilationSlug: String?
    private let showsBackups: Bool
    private let showsEmulatorSaves: Bool
    private let repository: any CloudRepository
    private let settings: any SettingsRepository
    private let eventSink: AsyncStream<GameCloudEvent>.Continuation
    private var refreshJob: Task<Void, Never>?
    private var isRefreshJobRunning = false
    private var gamesJob: Task<Void, Never>?
    private var filesJob: Task<Void, Never>?

    init(
        gameId: String,
        title: String,
        recompilationSlug: String?,
        repository: any CloudRepository,
        settings: any SettingsRepository
    ) {
        self.gameId = gameId
        self.recompilationSlug = recompilationSlug
        self.repository = repository
        self.settings = settings
        let shop = gameId.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? gameId
        showsBackups = recompilationSlug == nil && CloudRepositoryConstants.backupShops.contains(shop)
        showsEmulatorSaves = recompilationSlug == nil && shop == LibraryGame.classicsShop
        state = GameCloudUiState(title: title, active: repository.currentCloudActive, showsBackups: showsBackups)
        (events, eventSink) = AsyncStream.makeStream()
    }

    func start() async {
        defer {
            refreshJob?.cancel()
            gamesJob?.cancel()
            filesJob?.cancel()
        }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [repository] in
                for await active in repository.cloudActive {
                    await self.setActive(active)
                }
            }
            group.addTask { [settings] in
                for await value in settings.settings() {
                    await self.setSubscription(value.cloud)
                }
            }
            group.addTask { [repository] in
                for await _ in repository.changes {
                    await self.loadGamesIfActive()
                }
            }
        }
    }

    private func setSubscription(_ cloud: CloudSubscription?) {
        if state.subscription != cloud { state.subscription = cloud }
    }

    private func setActive(_ active: Bool) {
        state.active = active
        if active { refresh() }
    }

    private func loadGamesIfActive() {
        if state.active { loadGames() }
    }

    func pullToRefresh() async {
        guard !refreshing, !isRefreshJobRunning else { return }
        refreshing = true
        refresh(quietly: true)
        await refreshJob?.value
        refreshing = false
    }

    func refresh(quietly: Bool = false) {
        refreshJob?.cancel()
        refreshJob = Task { [weak self] in
            guard let self else { return }
            isRefreshJobRunning = true
            defer { isRefreshJobRunning = false }
            if !quietly {
                state.snapshot = .loading
                state.backups = showsBackups ? .loading : .ready([])
                state.emulatorSaves = showsEmulatorSaves ? .loading : .ready([])
            }
            let gameId = gameId, slug = recompilationSlug
            let showsBackups = showsBackups, showsEmulatorSaves = showsEmulatorSaves
            let repository = repository
            async let snapshot = cloudLoad { try await repository.snapshot(gameId: gameId, recompilationSlug: slug) }
            async let backups = showsBackups
                ? cloudLoad { try await repository.backups(gameId: gameId) }
                : CloudLoad<[CloudBackup]>.ready([])
            async let saves = showsEmulatorSaves
                ? cloudLoad { try await repository.emulatorSaves(gameId: gameId) }
                : CloudLoad<[EmulatorSave]>.ready([])
            guard let loads = try? await (snapshot, backups, saves) else { return }
            state.snapshot = loads.0.orKept(state.snapshot, quietly: quietly)
            state.backups = loads.1.orKept(state.backups, quietly: quietly)
            state.emulatorSaves = loads.2.orKept(state.emulatorSaves, quietly: quietly)
            if (loads.0.isFailed || loads.1.isFailed || loads.2.isFailed) && refreshing {
                eventSink.yield(.refreshFailed)
            }
        }
        loadGames()
    }

    private func loadGames() {
        gamesJob?.cancel()
        gamesJob = Task { [weak self] in
            guard let self else { return }
            guard let games = try? await cloudLoad({ try await repository.cloudGames() }) else { return }
            if games.isReady || !state.games.isReady { state.games = games }
        }
    }

    func deleteSnapshot() {
        act(failure: .snapshotDeleteFailed) { [self] in
            if try await repository.deleteSnapshot(gameId: gameId, recompilationSlug: recompilationSlug) {
                state.snapshot = .ready(nil)
                return .snapshotDeleted
            }
            return .snapshotDeleteFailed
        }
    }

    func rename(_ backup: CloudBackup, label: String) {
        act { [self] in
            if try await repository.renameBackup(backupId: backup.id, label: label) {
                updateBackups { list in
                    list.map { item in
                        var item = item
                        if item.id == backup.id { item.label = label.trimmingCharacters(in: .whitespacesAndNewlines) }
                        return item
                    }
                }
                return .backupRenamed
            }
            return .actionFailed
        }
    }

    func setPinned(_ backup: CloudBackup, pinned: Bool) {
        act { [self] in
            switch try await repository.setBackupPinned(backupId: backup.id, pinned: pinned) {
            case .done:
                updateBackups { list in
                    list.map { item in
                        var item = item
                        if item.id == backup.id { item.isPinned = pinned }
                        return item
                    }
                    .sorted { ($0.isPinned ? 1 : 0, $0.createdAt) > ($1.isPinned ? 1 : 0, $1.createdAt) }
                }
                return pinned ? .backupPinned : .backupUnpinned
            case .pinLimitReached: return .pinLimitReached
            case .pinnedCannotBeDeleted, .failed: return .actionFailed
            }
        }
    }

    func delete(_ backup: CloudBackup) {
        act { [self] in
            switch try await repository.deleteBackup(backupId: backup.id) {
            case .done:
                updateBackups { $0.filter { $0.id != backup.id } }
                return .backupDeleted
            case .pinnedCannotBeDeleted: return .pinnedCannotBeDeleted
            case .pinLimitReached, .failed: return .actionFailed
            }
        }
    }

    func showFiles(snapshotId: String) {
        filesJob?.cancel()
        filesJob = Task { [weak self] in
            guard let self else { return }
            state.files = .loading
            guard let files = try? await cloudLoad({ try await repository.snapshotFiles(snapshotId: snapshotId) }) else { return }
            state.files = files
        }
    }

    func hideFiles() {
        filesJob?.cancel()
        state.files = nil
    }

    func renameEmulatorSave(_ save: EmulatorSave, label: String) {
        act { [self] in
            if try await repository.renameEmulatorSave(saveId: save.id, label: label) {
                let saved = String(label.trimmingCharacters(in: .whitespacesAndNewlines).prefix(CloudRepositoryConstants.backupLabelMax))
                updateEmulatorSaves { list in
                    list.map { item in
                        var item = item
                        if item.id == save.id {
                            item.name = saved
                            item.label = saved
                        }
                        return item
                    }
                }
                return .emulatorSaveRenamed
            }
            return .actionFailed
        }
    }

    func deleteEmulatorSave(_ save: EmulatorSave) {
        act { [self] in
            if try await repository.deleteEmulatorSave(saveId: save.id) {
                updateEmulatorSaves { $0.filter { $0.id != save.id } }
                return .emulatorSaveDeleted
            }
            return .actionFailed
        }
    }

    private func updateEmulatorSaves(_ transform: ([EmulatorSave]) -> [EmulatorSave]) {
        if let saves = state.emulatorSaves.value { state.emulatorSaves = .ready(transform(saves)) }
    }

    private func updateBackups(_ transform: ([CloudBackup]) -> [CloudBackup]) {
        if let backups = state.backups.value { state.backups = .ready(transform(backups)) }
    }

    /// Runs one mutation at a time; a repository error counts as a failed action.
    private func act(failure: GameCloudEvent = .actionFailed, _ block: @escaping () async throws -> GameCloudEvent) {
        guard !state.busy else { return }
        state.busy = true
        Task { [weak self] in
            let event: GameCloudEvent
            do {
                event = try await block()
            } catch {
                event = failure
            }
            guard let self else { return }
            state.busy = false
            eventSink.yield(event)
        }
    }
}

// MARK: - A cloud gift

struct CloudGiftUiState: Equatable {
    var gift: CloudLoad<CloudGift> = .loading
    var accepting = false
}

enum CloudGiftEvent: Sendable {
    case accepted
    case acceptFailed

    var message: String {
        switch self {
        case .accepted: "Hydra Cloud is active. Enjoy!"
        case .acceptFailed: "Couldn't accept the gift. Try again."
        }
    }
}

/// The gifts whose screen is open, so the gift prompt doesn't offer one the person is already looking at.
@MainActor
final class OpenCloudGifts {
    static let shared = OpenCloudGifts()

    private(set) var ids: Set<String> = []
    private var observers: [UUID: (Set<String>) -> Void] = [:]

    func open(_ id: String) { update { $0.insert(id) } }
    func close(_ id: String) { update { $0.remove(id) } }

    /// Calls `handler` with the open ids on every change until the returned token is removed.
    func observe(_ handler: @escaping (Set<String>) -> Void) -> UUID {
        let token = UUID()
        observers[token] = handler
        handler(ids)
        return token
    }

    func stopObserving(_ token: UUID) { observers[token] = nil }

    private func update(_ change: (inout Set<String>) -> Void) {
        var next = ids
        change(&next)
        guard next != ids else { return }
        ids = next
        for handler in observers.values { handler(next) }
    }
}

@MainActor @Observable
final class CloudGiftViewModel {
    private(set) var state = CloudGiftUiState()
    let events: AsyncStream<CloudGiftEvent>

    private let giftId: String
    private let repository: any CloudRepository
    private let openGifts: OpenCloudGifts
    private let eventSink: AsyncStream<CloudGiftEvent>.Continuation

    init(giftId: String, repository: any CloudRepository, openGifts: OpenCloudGifts = .shared) {
        self.giftId = giftId
        self.repository = repository
        self.openGifts = openGifts
        (events, eventSink) = AsyncStream.makeStream()
    }

    /// The screen is showing: the gift prompt must not offer this gift too.
    func opened() { openGifts.open(giftId) }

    func closed() { openGifts.close(giftId) }

    func load() async {
        state.gift = .loading
        guard let gift = try? await cloudLoad({ try await repository.gift(giftId: giftId) }) else { return }
        state.gift = gift
    }

    func accept() {
        guard !state.accepting else { return }
        state.accepting = true
        Task { [weak self] in
            guard let self else { return }
            let accepted = (try? await repository.acceptGift(giftId: giftId)) ?? false
            state.accepting = false
            eventSink.yield(accepted ? .accepted : .acceptFailed)
        }
    }
}
