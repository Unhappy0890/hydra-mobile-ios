import Foundation
import Observation
import HydraData
import HydraModel

struct BoardFilters: Hashable, Sendable {
    var period: LeaderboardPeriod = .week
    var scope: LeaderboardScope = .global
}

/// The Ranking tab's state and intents. Android's `LeaderboardsViewModel`.
@MainActor @Observable
final class LeaderboardsViewModel {
    private(set) var enabled: Bool
    private(set) var signedIn: Bool
    private(set) var filters: BoardFilters
    private(set) var me: LeaderboardUser?
    private(set) var boards: Load<LeaderboardBundle> = .loading
    private(set) var games: Load<[MyGameRanking]> = .loading

    private let repository: any LeaderboardsRepository
    private let session: any SessionRepository
    private let displayPreferences: any DisplayPreferencesRepository

    private struct Key: Equatable {
        var enabled: Bool
        var signedIn: Bool
        var filters: BoardFilters
    }

    private var loadedKey: Key?
    private var reloadTask: Task<Void, Never>?
    /// Bumped by `retry`, so a retry starts over instead of showing a snapshot.
    private var reloads = 0

    /// The last good load of each signed-in state and filter pair.
    private struct SnapshotKey: Hashable {
        var signedIn: Bool
        var filters: BoardFilters
    }

    private struct Snapshot {
        var boards: Load<LeaderboardBundle>
        var games: Load<[MyGameRanking]>
        var reload: Int
        var loadedAt: ContinuousClock.Instant
    }

    private var snapshots: [SnapshotKey: Snapshot] = [:]

    /// A snapshot this young is shown as is; an older one is shown while it refreshes.
    static let snapshotFreshFor: Duration = .seconds(5 * 60)

    init(repository: any LeaderboardsRepository, session: any SessionRepository, displayPreferences: any DisplayPreferencesRepository) {
        self.repository = repository
        self.session = session
        self.displayPreferences = displayPreferences
        let signedIn = session.currentSignedIn
        self.enabled = repository.currentFeatures.enabled
        self.signedIn = signedIn
        self.filters = BoardFilters(
            period: displayPreferences.currentPreferences.leaderboardPeriod,
            scope: signedIn ? displayPreferences.currentPreferences.leaderboardScope : .global
        )
    }

    /// Observes the feature flag and the session for as long as the screen is up. Leaving
    /// mid-load (another tab, a pushed board) drops the load; the next appearance starts it again.
    func start() async {
        reloadIfNeeded()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.observeFeatures() }
            group.addTask { await self.observeSession() }
        }
        // Signed out, games never load (they stay `.loading`), so only a signed-in key waits on them.
        if boards.isLoading || (loadedKey?.signedIn == true && games.isLoading) {
            reloadTask?.cancel()
            loadedKey = nil
        }
    }

    private func observeFeatures() async {
        for await features in repository.features {
            enabled = features.enabled
            reloadIfNeeded()
        }
    }

    private func observeSession() async {
        for await signedIn in session.signedIn {
            // The session replays itself to every appearance; only a change resets the scope.
            let changed = signedIn != self.signedIn
            self.signedIn = signedIn
            if !signedIn { me = nil }
            if changed { filters.scope = savedScope(signedIn: signedIn) }
            reloadIfNeeded()
            if signedIn, me == nil, let viewer = try? await viewerOrNil(repository) { me = viewer }
        }
    }

    func setPeriod(_ period: LeaderboardPeriod) {
        filters.period = period
        saveFilters()
        reloadIfNeeded()
    }

    func setScope(_ scope: LeaderboardScope) {
        guard signedIn else { return }
        filters.scope = scope
        saveFilters()
        reloadIfNeeded()
    }

    func retry() {
        reloads += 1
        loadedKey = nil
        reloadIfNeeded()
    }

    /// Reloads when what the boards depend on changed (or on `retry`), dropping any load in flight.
    private func reloadIfNeeded() {
        let key = Key(enabled: enabled, signedIn: signedIn, filters: filters)
        guard key != loadedKey else { return }
        loadedKey = key
        reloadTask?.cancel()
        guard key.enabled else {
            boards = .unavailable
            games = .unavailable
            return
        }
        // Switching back to a period or scope shows what it loaded before; a retry starts over.
        let snapshotKey = SnapshotKey(signedIn: key.signedIn, filters: key.filters)
        let cached = snapshots[snapshotKey].flatMap { $0.reload == reloads ? $0 : nil }
        if let cached {
            boards = cached.boards
            games = cached.games
            if ContinuousClock.now - cached.loadedAt < Self.snapshotFreshFor { return }
        } else {
            boards = .loading
            games = .loading
        }
        let generation = reloads
        reloadTask = Task { await self.reload(key, into: snapshotKey, keepShown: cached != nil, generation: generation) }
    }

    /// Loads the boards for `key`. Refreshing a stale snapshot (`keepShown`) keeps it on screen
    /// if the refresh fails.
    private func reload(_ key: Key, into snapshotKey: SnapshotKey, keepShown: Bool, generation: Int) async {
        async let loadedBoards = self.loadBoards(key.filters, keepShown: keepShown)
        async let loadedGames = self.loadGames(key.filters, signedIn: key.signedIn, keepShown: keepShown)
        let (boards, games) = await (loadedBoards, loadedGames)
        guard !Task.isCancelled, let boards, boards.isReady, !key.signedIn || games?.isReady == true else { return }
        snapshots[snapshotKey] = Snapshot(boards: boards, games: games ?? .loading, reload: generation, loadedAt: .now)
    }

    private func loadBoards(_ filters: BoardFilters, keepShown: Bool) async -> Load<LeaderboardBundle>? {
        let repository = repository
        do {
            let result = try await load { try await repository.globalBoards(period: filters.period, scope: filters.scope) }
            if !Task.isCancelled && (!keepShown || result.isReady) { boards = result }
            return result
        } catch {
            return nil
        }
    }

    /// Signed out, games never load: they stay `.loading`.
    private func loadGames(_ filters: BoardFilters, signedIn: Bool, keepShown: Bool) async -> Load<[MyGameRanking]>? {
        guard signedIn else { return nil }
        let repository = repository
        do {
            let result = try await load { try await repository.myGames(period: filters.period, scope: filters.scope) }
            if !Task.isCancelled && (!keepShown || result.isReady) { games = result }
            return result
        } catch {
            return nil
        }
    }

    private func savedScope(signedIn: Bool) -> LeaderboardScope {
        signedIn ? displayPreferences.currentPreferences.leaderboardScope : .global
    }

    private func saveFilters() {
        let scope = signedIn ? filters.scope : displayPreferences.currentPreferences.leaderboardScope
        displayPreferences.setLeaderboardFilters(period: filters.period, scope: scope)
    }
}
