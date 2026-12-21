import Foundation
import HydraData
import HydraModel
import HydraUI
import Observation

enum BlockedUsersUiState: Equatable {
    case loading
    case error
    case success(users: [BlockedUser], unblocking: Set<String> = [])
}

enum BlockedUsersEvent: Equatable {
    case unblocked(displayName: String)
    case unblockFailed

    var message: String {
        switch self {
        case let .unblocked(name): String(localized: "\(name) is unblocked", bundle: #bundle)
        case .unblockFailed: String(localized: "Couldn't unblock. Try again.", bundle: #bundle)
        }
    }
}

/// Android's `BlockedUsersViewModel`.
@MainActor @Observable
final class BlockedUsersViewModel {
    private(set) var state: BlockedUsersUiState = .loading

    @ObservationIgnored private let eventQueue = EventQueue<BlockedUsersEvent>()
    @ObservationIgnored private let settingsRepository: any SettingsRepository
    @ObservationIgnored private var loaded = false

    init(settingsRepository: any SettingsRepository) {
        self.settingsRepository = settingsRepository
    }

    /// What to tell the person, for the screen to collect while it's on screen.
    func events() -> AsyncStream<BlockedUsersEvent> { eventQueue.stream() }

    /// The first load, Android's `init { load() }`. Coming back from a profile doesn't load again;
    /// a load the screen left before it finished does run again.
    func start() async {
        guard !loaded else { return }
        await load()
    }

    func load() async {
        state = .loading
        do {
            state = .success(users: try await settingsRepository.blockedUsers())
        } catch is CancellationError {
            return
        } catch {
            state = .error
        }
        loaded = true
    }

    func unblock(_ blocked: BlockedUser) async {
        let userId = blocked.user.id
        guard case let .success(users, unblocking) = state, !unblocking.contains(userId) else { return }
        state = .success(users: users, unblocking: unblocking.union([userId]))
        let unblocked = (try? await settingsRepository.unblock(userId: userId)) ?? false
        if case let .success(latestUsers, latestUnblocking) = state {
            state = .success(
                users: unblocked ? latestUsers.filter { $0.user.id != userId } : latestUsers,
                unblocking: latestUnblocking.subtracting([userId])
            )
        }
        eventQueue.send(unblocked ? .unblocked(displayName: blocked.user.displayName) : .unblockFailed)
    }
}
