import Foundation
import HydraModel

/// Recent Library searches on this device, newest first; kept apart from catalogue searches.
/// Android's `LibrarySearchHistoryRepository`.
public protocol LibrarySearchHistoryRepository: Sendable {
    /// The current list, then every change.
    var recentSearches: AsyncStream<[String]> { get }

    func add(_ query: String) async
    func remove(_ query: String) async
    func clear() async
}
