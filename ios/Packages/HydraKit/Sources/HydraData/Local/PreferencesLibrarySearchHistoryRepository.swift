import Foundation

/// Recent Library searches on this device, newest first; the desktop keeps them apart from
/// catalogue ones too. Unlike catalogue searches they keep their case, and a repeat in another
/// case replaces the older one. Android's `PreferencesLibrarySearchHistoryRepository`.
public final class PreferencesLibrarySearchHistoryRepository: LibrarySearchHistoryRepository {
    private static let key = "hydra_search.library_recent_searches"
    private static let limit = 10

    private let store: any KeyValueStore
    private let state: ValueBroadcast<[String]>

    public init(store: any KeyValueStore) {
        self.store = store
        state = ValueBroadcast((store.strings(forKey: Self.key) ?? []).filter { !$0.isBlank })
    }

    public var recentSearches: AsyncStream<[String]> { state.stream() }

    public func add(_ query: String) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return }
        save { searches in
            let others = searches.filter { $0.compare(q, options: .caseInsensitive) != .orderedSame }
            searches = Array(([q] + others).prefix(Self.limit))
        }
    }

    public func remove(_ query: String) async {
        save { searches in
            if let index = searches.firstIndex(of: query) { searches.remove(at: index) }
        }
    }

    public func clear() async {
        save { $0 = [] }
    }

    private func save(_ change: (inout [String]) -> Void) {
        state.update { searches in
            change(&searches)
            store.set(searches, forKey: Self.key)
        }
    }
}
