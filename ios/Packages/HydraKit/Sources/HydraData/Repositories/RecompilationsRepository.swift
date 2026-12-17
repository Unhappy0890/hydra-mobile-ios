import Foundation
import HydraModel

/// Recompilations (community ports) of games. Port of Android's `RecompilationsRepository` in
/// core/data/.../repository/Repositories.kt.
public protocol RecompilationsRepository: Sendable {
    /// Kotlin's `enabled: StateFlow`; replays the current value.
    var enabled: AsyncStream<Bool> { get }
    var currentEnabled: Bool { get }

    func forGame(gameId: String) async throws -> [RecompilationSummary]

    func details(objectId: String, slug: String) async throws -> RecompilationDetails

    func readme(objectId: String, slug: String, language: String) async throws -> RecompilationReadme

    func releases(objectId: String, slug: String) async throws -> [RecompilationRelease]
}
