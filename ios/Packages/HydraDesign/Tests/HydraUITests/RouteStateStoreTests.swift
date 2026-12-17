import Foundation
import Testing
@testable import HydraUI

@MainActor @Suite struct RouteStateStoreTests {
    private struct Filters: Codable, Equatable {
        var query: String
    }

    @Test func aScreenKeepsItsValuesUntilItsPopped() {
        let store = RouteStateStore()
        store.update(paths: [.home: [.search]])
        let slot = RouteStateSlot(store: store, tab: .home, route: .search)
        #expect(slot.value("search", as: Filters.self) == nil)
        slot.set("search", Filters(query: "witcher"))
        #expect(slot.value("search", as: Filters.self) == Filters(query: "witcher"))
        #expect(store.states == [.home: [0: ["search": #"{"query":"witcher"}"#]]])
        store.update(paths: [:])
        #expect(store.states.isEmpty)
        // Pushed again: a new screen, with nothing saved.
        store.update(paths: [.home: [.search]])
        #expect(RouteStateSlot(store: store, tab: .home, route: .search).value("search", as: Filters.self) == nil)
    }

    @Test func restoredValuesReachTheScreen() {
        let store = RouteStateStore(
            paths: [.home: [.game(gameId: "steam:1"), .achievements(gameId: "steam:1")]],
            states: [.home: [1: ["filter": #""locked""#]], .library: [0: ["x": "1"]]]
        )
        let slot = RouteStateSlot(store: store, tab: .home, route: .achievements(gameId: "steam:1"))
        #expect(slot.value("filter", as: String.self) == "locked")
        #expect(store.states == [.home: [1: ["filter": #""locked""#]]])
    }

    /// The same route twice in one stack: two screens, two sets of values. The one on top claims
    /// first; the one under it claims when it shows again (a swipe back, before the pop lands).
    @Test func theSameRouteTwiceKeepsTwoSets() {
        let search = AppRoute.search
        let store = RouteStateStore(
            paths: [.home: [search, .game(gameId: "steam:1"), search]],
            states: [.home: [0: ["q": #""first""#], 2: ["q": #""second""#]]]
        )
        let top = RouteStateSlot(store: store, tab: .home, route: search)
        #expect(top.value("q", as: String.self) == "second")
        let under = RouteStateSlot(store: store, tab: .home, route: search)
        #expect(under.value("q", as: String.self) == "first")
        top.set("q", "second, edited")
        #expect(under.value("q", as: String.self) == "first")
    }

    @Test func eachTabKeepsItsOwn() {
        let store = RouteStateStore()
        store.update(paths: [.home: [.search], .ranking: [.search]])
        RouteStateSlot(store: store, tab: .home, route: .search).set("q", "home")
        RouteStateSlot(store: store, tab: .ranking, route: .search).set("q", "ranking")
        #expect(store.states == [.home: [0: ["q": #""home""#]], .ranking: [0: ["q": #""ranking""#]]])
    }

    /// The surprise game rolling again replaces the top screen: the new one starts clean, and the
    /// old one can't write over it on its way out.
    @Test func aReplacedScreenStartsClean() {
        let first = AppRoute.game(gameId: "steam:1", fromSurprise: true)
        let second = AppRoute.game(gameId: "steam:2", fromSurprise: true)
        let store = RouteStateStore()
        store.update(paths: [.home: [first]])
        let old = RouteStateSlot(store: store, tab: .home, route: first)
        old.set("x", 1)
        store.update(paths: [.home: [second]])
        let new = RouteStateSlot(store: store, tab: .home, route: second)
        #expect(new.value("x", as: Int.self) == nil)
        old.set("x", 2)
        #expect(store.states.isEmpty)
    }

    /// A screen that shows before the shell has told the store about its push finds its place on
    /// the next read or write.
    @Test func aScreenAheadOfItsPathFindsItsPlaceLater() {
        let store = RouteStateStore()
        let slot = RouteStateSlot(store: store, tab: .home, route: .search)
        slot.set("q", "lost")
        #expect(slot.value("q", as: String.self) == nil)
        store.update(paths: [.home: [.search]])
        slot.set("q", "kept")
        #expect(slot.value("q", as: String.self) == "kept")
    }

    @Test func nilRemovesAValue() {
        let store = RouteStateStore()
        store.update(paths: [.home: [.search]])
        let slot = RouteStateSlot(store: store, tab: .home, route: .search)
        slot.set("q", "x")
        slot.set("q", nil as String?)
        #expect(store.states.isEmpty)
    }

    @Test func aValueThatNoLongerDecodesIsNil() {
        let store = RouteStateStore(paths: [.home: [.search]], states: [.home: [0: ["q": #"{"old":true}"#]]])
        #expect(RouteStateSlot(store: store, tab: .home, route: .search).value("q", as: Filters.self) == nil)
    }
}
