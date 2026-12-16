import Foundation
import Observation
import HydraData
import HydraModel

enum GameRankingBoard: Sendable, Hashable {
    case loading
    case failed
    case ready(metric: LeaderboardMetric, board: Leaderboard)

    var metric: LeaderboardMetric? {
        if case let .ready(metric, _) = self { metric } else { nil }
    }
}

struct GameRankingUiState: Sendable, Hashable {
    var visible = false
    var extended = false
    var signedIn = false
    var viewer: LeaderboardUser?
    var period = LeaderboardPeriod.week
    var scope = LeaderboardScope.global
    var board = GameRankingBoard.loading
    var metrics: [LeaderboardMetric] = []
}

/// Android's `GameRankingViewModel`: the game's leaderboard card. It reloads whenever the
/// features, the session or the filters change, dropping a load that's still running.
@MainActor @Observable
final class GameRankingViewModel {
    let gameId: String
    private(set) var uiState = GameRankingUiState()
    private(set) var metricId = LeaderboardMetric.playtime

    @ObservationIgnored private let repository: any LeaderboardsRepository
    @ObservationIgnored private let session: any SessionRepository
    @ObservationIgnored let tasks = ViewModelTasks()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var features: LeaderboardFeatures?
    @ObservationIgnored private var signedIn: Bool?
    @ObservationIgnored private var period = LeaderboardPeriod.week
    @ObservationIgnored private var scope = LeaderboardScope.global
    @ObservationIgnored private var lastRequest: RankingRequest?
    @ObservationIgnored private var boards: [String: Leaderboard] = [:]
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    init(gameId: String, repository: any LeaderboardsRepository, session: any SessionRepository) {
        self.gameId = gameId
        self.repository = repository
        self.session = session
    }

    convenience init(gameId: String, dependencies: HydraDependencies) {
        self.init(gameId: gameId, repository: dependencies.leaderboards, session: dependencies.session)
    }

    func start() {
        guard !started else { return }
        started = true
        let featureStream = repository.features
        let signedInStream = session.signedIn
        tasks.add(Task { [weak self] in
            for await value in featureStream {
                guard let self else { return }
                self.features = value
                self.inputsChanged()
            }
        })
        tasks.add(Task { [weak self] in
            for await value in signedInStream {
                guard let self else { return }
                self.signedIn = value
                self.inputsChanged()
            }
        })
    }

    func setPeriod(_ period: LeaderboardPeriod) {
        self.period = period
        inputsChanged()
    }

    func setScope(_ scope: LeaderboardScope) {
        self.scope = scope
        inputsChanged()
    }

    func retry() {
        inputsChanged(force: true)
    }

    func selectMetric(_ id: String) {
        guard case .ready = uiState.board,
              let metric = uiState.metrics.first(where: { $0.id == id }),
              let leaderboard = boards[id] else { return }
        metricId = id
        uiState.board = .ready(metric: metric, board: leaderboard)
    }

    private struct RankingRequest: Equatable {
        var visible: Bool
        var extended: Bool
        var signedIn: Bool
        var period: LeaderboardPeriod
        var scope: LeaderboardScope
    }

    /// Kotlin's `combine(…).collectLatest`: waits for both streams, skips a request equal to the
    /// last one (StateFlows don't repeat themselves), and cancels the load in flight.
    private func inputsChanged(force: Bool = false) {
        guard let features, let signedIn else { return }
        let request = RankingRequest(
            visible: features.enabled && LeaderboardsRepositoryConstants.hasBoard(gameId: gameId),
            extended: features.extended,
            signedIn: signedIn,
            period: period,
            scope: signedIn && features.extended ? scope : .global
        )
        guard force || request != lastRequest else { return }
        lastRequest = request
        loadTask?.cancel()
        boards = [:]
        uiState.visible = request.visible
        uiState.extended = request.extended
        uiState.signedIn = request.signedIn
        uiState.period = request.period
        uiState.scope = request.scope
        uiState.board = .loading
        uiState.metrics = []
        guard request.visible else { return }
        let task = Task { [weak self] in
            guard let self else { return }
            await self.load(request)
        }
        loadTask = task
        tasks.add(task)
    }

    private func load(_ request: RankingRequest) async {
        // A missing viewer only drops your own row; the board still shows.
        let viewer = request.signedIn ? (try? await repository.viewer()) ?? nil : nil
        guard !Task.isCancelled else { return }
        let board: GameRankingBoard?
        do {
            let bundle = try await repository.gameBoards(
                gameId: gameId, period: request.period, scope: request.scope, take: LeaderboardsRepositoryConstants.cardBoardSize
            )
            guard !Task.isCancelled else { return }
            boards = bundle.boards
            uiState.metrics = request.extended ? bundle.metrics.filter { bundle.boards[$0.id] != nil } : []
            let metric = bundle.metrics.first { $0.id == metricId }
                ?? bundle.metrics.first { $0.id == LeaderboardMetric.playtime }
                ?? bundle.metrics.first
            if let metric, let leaderboard = bundle.boards[metric.id] {
                board = .ready(metric: metric, board: leaderboard)
            } else {
                board = nil
            }
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            board = .failed
        }
        if let board {
            uiState.board = board
            uiState.viewer = viewer
        } else {
            uiState.visible = false
        }
    }
}
