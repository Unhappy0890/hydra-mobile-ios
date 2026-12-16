import Foundation
import Observation
import HydraData
import HydraModel

/// Streaks among friends and the viewer's play activity. Android's `LeaderboardStatsViewModel`.
@MainActor @Observable
final class LeaderboardStatsViewModel {
    private(set) var me: LeaderboardUser?
    private(set) var activity: Load<PlayActivity> = .loading
    private(set) var streaks: Load<[FriendStreak]> = .loading

    private let repository: any LeaderboardsRepository
    private var job: Task<Void, Never>?

    init(repository: any LeaderboardsRepository) {
        self.repository = repository
    }

    /// Loads once; later appearances keep what's shown.
    func start() async {
        if job == nil { retry() }
    }

    func retry() {
        job?.cancel()
        activity = .loading
        streaks = .loading
        job = Task { await reload() }
    }

    private func reload() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadViewer() }
            group.addTask { await self.loadActivity() }
            group.addTask { await self.loadStreaks() }
        }
    }

    private func loadViewer() async {
        let repository = repository
        guard let viewer = try? await viewerOrNil(repository) else { return }
        if !Task.isCancelled { me = viewer }
    }

    private func loadActivity() async {
        let repository = repository
        do {
            let result = try await load { try await repository.playActivity() }
            if !Task.isCancelled { activity = result }
        } catch {}
    }

    private func loadStreaks() async {
        let repository = repository
        do {
            let result = try await load { try await repository.friendStreaks() }
            if !Task.isCancelled { streaks = result }
        } catch {}
    }
}
