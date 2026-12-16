import Foundation
import Observation
import HydraData
import HydraModel

struct BoardFilters: Equatable, Sendable {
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
        boards = .loading
        games = .loading
        reloadTask = Task { await reload(key) }
    }

    private func reload(_ key: Key) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadBoards(key.filters) }
            if key.signedIn { group.addTask { await self.loadGames(key.filters) } }
        }
    }

    private func loadBoards(_ filters: BoardFilters) async {
        let repository = repository
        do {
            let result = try await load { try await repository.globalBoards(period: filters.period, scope: filters.scope) }
            if !Task.isCancelled { boards = result }
        } catch {}
    }

    private func loadGames(_ filters: BoardFilters) async {
        let repository = repository
        do {
            let result = try await load { try await repository.myGames(period: filters.period, scope: filters.scope) }
            if !Task.isCancelled { games = result }
        } catch {}
    }

    private func savedScope(signedIn: Bool) -> LeaderboardScope {
        signedIn ? displayPreferences.currentPreferences.leaderboardScope : .global
    }

    private func saveFilters() {
        let scope = signedIn ? filters.scope : displayPreferences.currentPreferences.leaderboardScope
        displayPreferences.setLeaderboardFilters(period: filters.period, scope: scope)
    }
}
