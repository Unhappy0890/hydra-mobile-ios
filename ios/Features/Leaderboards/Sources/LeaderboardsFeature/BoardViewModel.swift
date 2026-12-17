import Foundation
import Observation
import HydraData
import HydraModel
import HydraUI

struct BoardGame: Equatable, Sendable {
    var id: String
    var title: String
    var coverUrl: String?
}

/// One metric's board, global or a game's. Android's `BoardViewModel`.
@MainActor @Observable
final class BoardViewModel {
    let metricId: String
    let game: BoardGame?
    private(set) var features: LeaderboardFeatures
    private(set) var signedIn: Bool
    private(set) var filters: BoardFilters
    private(set) var me: LeaderboardUser?
    private(set) var boards: Load<LeaderboardBundle> = .loading
    private(set) var extraRows = 0

    /// Outcomes of reports the person sent, for the screen to toast.
    /// Report outcomes for the screen's toasts. A fresh subscription per appearance; outcomes that
    /// land while the board is covered wait for it (Android's buffered channel).
    let reportOutcomes = EventQueue<LeaderboardReportResult>()

    private let repository: any LeaderboardsRepository
    private let session: any SessionRepository
    private let gameId: String?

    private struct Key: Equatable {
        var enabled: Bool
        var signedIn: Bool
        var filters: BoardFilters
    }

    private var loadedKey: Key?
    private var reloadTask: Task<Void, Never>?

    init(
        period: String,
        scope: String,
        metricId: String,
        gameId: String?,
        title: String,
        coverURL: URL?,
        repository: any LeaderboardsRepository,
        session: any SessionRepository
    ) {
        self.repository = repository
        self.session = session
        self.metricId = metricId
        self.gameId = gameId
        self.game = gameId.map { BoardGame(id: $0, title: title, coverUrl: coverURL?.absoluteString) }
        self.features = repository.currentFeatures
        self.signedIn = session.currentSignedIn
        self.filters = BoardFilters(
            period: LeaderboardPeriod.allCases.first { $0.apiValue == period } ?? .week,
            scope: LeaderboardScope.allCases.first { $0.apiValue == scope } ?? .global
        )
    }

    /// Runs while the board is on screen. When it goes away mid-load the load is dropped, and the
    /// next appearance starts it again.
    func start() async {
        reloadIfNeeded()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.observeFeatures() }
            group.addTask { await self.observeSession() }
        }
        if boards.isLoading {
            reloadTask?.cancel()
            loadedKey = nil
        }
    }

    private func observeFeatures() async {
        for await features in repository.features {
            self.features = features
            reloadIfNeeded()
        }
    }

    private func observeSession() async {
        for await signedIn in session.signedIn {
            self.signedIn = signedIn
            if !signedIn {
                me = nil
                filters.scope = .global
            }
            reloadIfNeeded()
            // The session replays itself to every appearance: the viewer is fetched once per sign-in.
            if signedIn, me == nil, let viewer = try? await viewerOrNil(repository) { me = viewer }
        }
    }

    func setPeriod(_ period: LeaderboardPeriod) {
        filters.period = period
        reloadIfNeeded()
    }

    func setScope(_ scope: LeaderboardScope) {
        filters.scope = scope
        reloadIfNeeded()
    }

    func showMore() {
        extraRows += boardStep
    }

    func retry() {
        loadedKey = nil
        reloadIfNeeded()
    }

    func report(_ entry: LeaderboardEntry, context: LeaderboardReportContext, description: String) {
        Task {
            let result = (try? await repository.report(entry: entry, context: context, description: description)) ?? .failed
            reportOutcomes.send(result)
        }
    }

    private func reloadIfNeeded() {
        let key = Key(enabled: features.enabled, signedIn: signedIn, filters: filters)
        guard key != loadedKey else { return }
        loadedKey = key
        reloadTask?.cancel()
        guard key.enabled else {
            boards = .unavailable
            return
        }
        boards = .loading
        extraRows = 0
        reloadTask = Task { await reload(key.filters) }
    }

    private func reload(_ filters: BoardFilters) async {
        let repository = repository
        let gameId = gameId
        let result = try? await load { @Sendable in
            if let gameId {
                try await repository.gameBoards(gameId: gameId, period: filters.period, scope: filters.scope, take: LeaderboardsRepositoryConstants.fullBoardSize)
            } else {
                try await repository.globalBoards(period: filters.period, scope: filters.scope)
            }
        }
        if let result, !Task.isCancelled { boards = result }
    }
}
