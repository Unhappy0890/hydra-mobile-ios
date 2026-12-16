import Foundation
import HydraData
import HydraModel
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
        case let .unblocked(name): "\(name) is unblocked"
        case .unblockFailed: "Couldn't unblock. Try again."
        }
    }
}

/// Android's `BlockedUsersViewModel`.
@MainActor @Observable
final class BlockedUsersViewModel {
    private(set) var state: BlockedUsersUiState = .loading

    /// Single consumer: the screen's `.task`.
    let events: AsyncStream<BlockedUsersEvent>
    @ObservationIgnored private let eventSink: AsyncStream<BlockedUsersEvent>.Continuation
    @ObservationIgnored private let settingsRepository: any SettingsRepository

    init(settingsRepository: any SettingsRepository) {
        self.settingsRepository = settingsRepository
        (events, eventSink) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(4))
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
        eventSink.yield(unblocked ? .unblocked(displayName: blocked.user.displayName) : .unblockFailed)
    }
}
