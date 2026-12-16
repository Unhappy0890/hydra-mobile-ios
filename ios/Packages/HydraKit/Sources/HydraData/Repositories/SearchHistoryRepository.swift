import Foundation
import HydraModel

/// Recent catalogue searches on this device, newest first. Android's `SearchHistoryRepository`.
public protocol SearchHistoryRepository: Sendable {
    /// The current list, then every change.
    var recentSearches: AsyncStream<[String]> { get }

    func add(_ query: String) async
    func remove(_ query: String) async
    func clear() async
}
