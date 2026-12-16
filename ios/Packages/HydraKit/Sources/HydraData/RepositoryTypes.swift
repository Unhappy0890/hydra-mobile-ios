import Foundation
import HydraModel

/// Thrown when content exists but the viewer isn't allowed to see it. Android's `ContentWithheldException`.
public struct ContentWithheldError: Error, Sendable, Equatable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }
}

/// Push registration. Port of Android's `PushRepository` in core/data/.../repository/Repositories.kt.
/// Not part of `HydraDependencies` yet; whoever ports push wires it.
public protocol PushRepository: Sendable {
    /// Whether push is available on this device; nil until known. Kotlin's `availability: StateFlow<Boolean?>`.
    var availability: AsyncStream<Bool?> { get }
    var currentAvailability: Bool? { get }
    /// Sends the device's push address (the APNs token on iOS); false when the server refused it.
    func register(token: String) async throws -> Bool
    func signedInUserId() async throws -> String?
    func isCurrentUser(userId: String) -> Bool
}
