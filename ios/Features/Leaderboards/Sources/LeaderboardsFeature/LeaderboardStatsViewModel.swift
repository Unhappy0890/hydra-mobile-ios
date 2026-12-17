import Foundation
import Observation
import HydraData
import HydraModel

/// Streaks among friends and the viewer's play activity. Android's `LeaderboardStatsViewModel`.
///
/// The screen runs `load()` in `.task(id: reloads)`: a retry bumps `reloads`, which cancels the
/// load in flight and starts a new one (Android's `job?.cancel()`), and leaving the screen cancels
/// it too. A load that finished isn't repeated when the screen comes back.
@MainActor @Observable
final class LeaderboardStatsViewModel {
    private(set) var me: LeaderboardUser?
    private(set) var activity: Load<PlayActivity> = .loading
    private(set) var streaks: Load<[FriendStreak]> = .loading
    /// Bumped by `retry()`; the screen's load task is keyed on it.
    private(set) var reloads = 0

    private let repository: any LeaderboardsRepository
    private var loaded: Int?

    init(repository: any LeaderboardsRepository) {
        self.repository = repository
    }

    func load() async {
        guard loaded != reloads else { return }
        let token = reloads
        activity = .loading
        streaks = .loading
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.loadViewer() }
            group.addTask { await self.loadActivity() }
            group.addTask { await self.loadStreaks() }
        }
        if !Task.isCancelled { loaded = token }
    }

    /// Reloads both cards; keeps `me`.
    func retry() {
        reloads += 1
    }

    private func loadViewer() async {
        let repository = repository
        guard let viewer = try? await viewerOrNil(repository) else { return }
        if !Task.isCancelled { me = viewer }
    }

    private func loadActivity() async {
        let repository = repository
        do {
            let result = try await LeaderboardsFeature.load { try await repository.playActivity() }
            if !Task.isCancelled { activity = result }
        } catch {}
    }

    private func loadStreaks() async {
        let repository = repository
        do {
            let result = try await LeaderboardsFeature.load { try await repository.friendStreaks() }
            if !Task.isCancelled { streaks = result }
        } catch {}
    }
}
