import Foundation

/// Recent searches on this device, newest first. Android's `PreferencesSearchHistoryRepository`.
public final class PreferencesSearchHistoryRepository: SearchHistoryRepository {
    private static let key = "hydra_search.recent_searches"
    private static let limit = 10

    private let store: any KeyValueStore
    private let state: ValueBroadcast<[String]>

    public init(store: any KeyValueStore) {
        self.store = store
        state = ValueBroadcast((store.strings(forKey: Self.key) ?? []).filter { !$0.isBlank })
    }

    public var recentSearches: AsyncStream<[String]> { state.stream() }

    public func add(_ query: String) async {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return }
        save { searches in
            searches = Array(([q] + searches.filter { $0 != q }).prefix(Self.limit))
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

    /// Changes and saves under one lock, so the stored list always matches the published one.
    private func save(_ change: (inout [String]) -> Void) {
        state.update { searches in
            change(&searches)
            store.set(searches, forKey: Self.key)
        }
    }
}
