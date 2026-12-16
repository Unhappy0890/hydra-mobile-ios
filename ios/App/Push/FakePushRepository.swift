#if DEBUG
import Foundation
import HydraData
import HydraModel

/// Push for `-HydraFakes YES`: available while the fake session is signed in, every registration
/// accepted, and pushes are for `FakeData.me`. Lets the APNs flow and push taps run without a server.
nonisolated final class FakePushRepository: PushRepository {
    private let session: any SessionRepository
    private let state = ValueBroadcast<Bool?>(nil)
    private let observation: Task<Void, Never>

    init(session: any SessionRepository) {
        self.session = session
        observation = Task { [state] in
            for await signedIn in session.signedIn { state.send(signedIn) }
        }
    }

    deinit {
        observation.cancel()
    }

    var availability: AsyncStream<Bool?> { state.stream() }
    var currentAvailability: Bool? { state.value }

    func register(installationId: String) async throws -> Bool { true }

    func signedInUserId() async throws -> String? {
        session.currentSignedIn ? FakeData.me.id : nil
    }

    func isCurrentUser(userId: String) -> Bool {
        session.currentSignedIn && userId == FakeData.me.id
    }
}
#endif
