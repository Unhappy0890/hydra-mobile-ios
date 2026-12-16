import Foundation
import HydraModel

/// Push for `-HydraFakes YES`: available while the fake session is signed in, every registration
/// accepted, and pushes are for `FakeData.me`. Lets the APNs flow and push taps run without a server.
public final class FakePushRepository: PushRepository {
    private let session: any SessionRepository
    private let state = ValueBroadcast<Bool?>(nil)
    private let observation: Task<Void, Never>

    public init(session: any SessionRepository) {
        self.session = session
        observation = Task { [state] in
            for await signedIn in session.signedIn { state.send(signedIn) }
        }
    }

    deinit {
        observation.cancel()
    }

    public var availability: AsyncStream<Bool?> { state.stream() }
    public var currentAvailability: Bool? { state.value }

    public func register(token: String) async throws -> Bool { true }

    public func signedInUserId() async throws -> String? {
        session.currentSignedIn ? FakeData.me.id : nil
    }

    public func isCurrentUser(userId: String) -> Bool {
        session.currentSignedIn && userId == FakeData.me.id
    }
}
