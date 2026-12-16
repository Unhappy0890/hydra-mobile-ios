import Foundation
import HydraData

/// The pushed screens' saved values: tab → position in that tab's path → key → JSON
/// (`RouteStateStore`, `@RouteSaved`).
public typealias RouteStates = [AppTab: [Int: [String: String]]]

/// Whose navigation a save is: Android's saved back stack belongs to the task, which signing out
/// or switching accounts ends, so a stack saved for one session never opens in another.
public enum NavigationOwner: Hashable, Sendable {
    case guest
    case user(String)

    /// Who's using the app now: the guest, or the signed-in user's id. Nil when the id can't be
    /// found within `timeout` (no saved account and no network); a save is then skipped, and a
    /// restore doesn't happen, rather than guess. `expecting` lets a saved owner be confirmed
    /// without waiting when the account is already loaded.
    public static func current(
        session: any SessionRepository,
        push: any PushRepository,
        expecting expected: NavigationOwner? = nil,
        timeout: Duration = .seconds(10)
    ) async -> NavigationOwner? {
        guard session.currentSignedIn else { return .guest }
        if case let .user(id)? = expected, push.isCurrentUser(userId: id) { return .user(id) }
        let id = await firstValue(within: timeout) { try? await push.signedInUserId() }
        guard let id, session.currentSignedIn else { return nil }
        return .user(id)
    }
}

/// What the tab shell keeps in scene storage: each tab's pushed screens and their own saved state
/// (Android's `SavedStateHandle` per back-stack entry), so they come back when iOS ends the app in
/// the background. iOS drops scene storage when the person closes the app from the app switcher,
/// as Android drops a task's saved state when it's swiped away.
///
/// On disk, JSON: `{"v":1,"owner":"<user id>","paths":{"home":[<route>…]},"states":{"home":{"1":{"search":"<json>"}}}}`.
/// `owner` is left out for a guest; routes are `AppRoute`'s own stable encoding.
public struct SavedNavigation: Equatable, Sendable {
    /// The `@SceneStorage` key.
    public static let storageKey = "hydra.navigation"
    /// The format. A save in any other is dropped whole.
    public static let version = 1

    public var owner: NavigationOwner
    /// Each tab's pushed screens, bottom first. Tabs with nothing pushed are left out.
    public var paths: [AppTab: [AppRoute]]
    /// The pushed screens' saved values, by tab and position in that tab's path.
    public var states: RouteStates

    public init(owner: NavigationOwner, paths: [AppTab: [AppRoute]], states: RouteStates = [:]) {
        self.owner = owner
        self.paths = paths.filter { !$0.value.isEmpty }
        self.states = Self.pruned(states, to: self.paths)
    }

    /// What `@SceneStorage` holds: JSON, or nothing when no tab has a screen pushed.
    public var encoded: Data {
        guard !paths.isEmpty else { return Data() }
        let wire = Wire(
            v: Self.version,
            owner: owner.userId,
            paths: Dictionary(uniqueKeysWithValues: paths.map { ($0.key.rawValue, SavedRoutes(routes: $0.value)) }),
            states: states.isEmpty ? nil : Dictionary(uniqueKeysWithValues: states.map { tab, byIndex in
                (tab.rawValue, Dictionary(uniqueKeysWithValues: byIndex.map { (String($0.key), $0.value) }))
            })
        )
        return (try? JSONEncoder().encode(wire)) ?? Data()
    }

    /// A save read back. A tab this build doesn't have is dropped; a route it can't read is dropped
    /// with every screen pushed after it, since those were opened from it; nil for an empty save,
    /// another format version, or JSON it can't read at all.
    public static func decoded(_ data: Data) -> SavedNavigation? {
        guard !data.isEmpty, let wire = try? JSONDecoder().decode(Wire.self, from: data), wire.v == version else { return nil }
        var paths: [AppTab: [AppRoute]] = [:]
        for (name, saved) in wire.paths {
            if let tab = AppTab(rawValue: name) { paths[tab] = saved.routes }
        }
        var states: RouteStates = [:]
        for (name, byIndex) in wire.states ?? [:] {
            guard let tab = AppTab(rawValue: name) else { continue }
            for (position, values) in byIndex {
                if let index = Int(position) { states[tab, default: [:]][index] = values }
            }
        }
        let owner: NavigationOwner = wire.owner.map(NavigationOwner.user) ?? .guest
        let saved = SavedNavigation(owner: owner, paths: paths, states: states)
        return saved.paths.isEmpty ? nil : saved
    }

    /// What of this save to put back for `current`. Nothing when it belongs to another session
    /// (signed out since, someone else signed in, or the owner couldn't be confirmed). For a guest,
    /// each stack stops before its first account-only screen (`AppRoute.needsAccount`).
    public func restorable(for current: NavigationOwner?) -> SavedNavigation? {
        guard let current, current == owner else { return nil }
        guard current == .guest else { return self }
        let open = paths.mapValues { path in Array(path.prefix { !$0.needsAccount }) }
        let restored = SavedNavigation(owner: owner, paths: open, states: states)
        return restored.paths.isEmpty ? nil : restored
    }

    /// The save in `data` as far as it may be restored now, after checking whose it is (see
    /// `restorable(for:)`). A guest's save is checked at once; a user's waits at most `timeout`
    /// for their id, which is already loaded on most launches.
    public static func restoring(
        _ data: Data,
        session: any SessionRepository,
        push: any PushRepository,
        timeout: Duration = .seconds(1)
    ) async -> SavedNavigation? {
        guard let saved = decoded(data) else { return nil }
        let current: NavigationOwner? = switch saved.owner {
        case .guest: session.currentSignedIn ? nil : .guest
        case .user: await NavigationOwner.current(session: session, push: push, expecting: saved.owner, timeout: timeout)
        }
        return saved.restorable(for: current)
    }

    /// Values for screens still in a path only.
    static func pruned(_ states: RouteStates, to paths: [AppTab: [AppRoute]]) -> RouteStates {
        var kept: RouteStates = [:]
        for (tab, byIndex) in states {
            let count = paths[tab]?.count ?? 0
            let inPath = byIndex.filter { $0.key >= 0 && $0.key < count && !$0.value.isEmpty }
            if !inPath.isEmpty { kept[tab] = inPath }
        }
        return kept
    }

    private struct Wire: Codable {
        var v: Int
        var owner: String?
        var paths: [String: SavedRoutes]
        var states: [String: [String: [String: String]]]?
    }
}

/// A tab's saved routes, read up to the first one that can't be.
private struct SavedRoutes: Codable {
    var routes: [AppRoute]

    init(routes: [AppRoute]) { self.routes = routes }

    init(from decoder: any Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var routes: [AppRoute] = []
        while !container.isAtEnd {
            guard let route = try? container.decode(AppRoute.self) else { break }
            routes.append(route)
        }
        self.routes = routes
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(routes)
    }
}

private extension NavigationOwner {
    var userId: String? {
        if case let .user(id) = self { id } else { nil }
    }
}

/// `body`'s value, or nil when it takes longer than `timeout`.
private func firstValue<T: Sendable>(within timeout: Duration, _ body: @escaping @Sendable () async -> T?) async -> T? {
    await withTaskGroup(of: T?.self) { group in
        group.addTask { await body() }
        group.addTask {
            try? await Task.sleep(for: timeout)
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}
