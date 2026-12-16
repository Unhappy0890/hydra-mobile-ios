import Foundation
import HydraModel
import HydraNetwork
import Synchronization

// State, constants and small helpers behind `NetworkCatalogueRepository`.

/// The API's page size limits for search, reviews and replies.
let catalogueMinPageSize = 5
let catalogueMaxPageSize = 100
let catalogueMaxReviewLookupPages = 5
let catalogueSurpriseLists = 4
let catalogueCombinedTimeoutMillis = 5_000
let catalogueSteamDescriptionsTimeoutMillis = 4_000
let catalogueSubscriptionRequired = "subscription/active-subscription-required"
let catalogueProfileNotVisible = "profile/profile-not-visibile"
let catalogueRecompilationFilter = "has"
let catalogueCardStatsTTLMillis: Int64 = 30 * 60 * 1000
let catalogueDetailsTTLMillis: Int64 = 15 * 60 * 1000
let catalogueCardStatsCacheSize = 200
let catalogueCardStatsBackoffMillis: Int64 = 60 * 1000
let catalogueTransientHTTPCodes: Set<Int> = [408, 429]
let catalogueCombinedShops: Set<String> = ["steam", "epic"]
let catalogueSteamMetadataLanguages: Set<String> = ["en", "es", "pt", "ru", "fr"]

/// Remote part of a game page; small in-memory cache so back navigation is instant.
struct CatalogueRemoteDetails: Sendable {
    var game: Game
    var media: [GameMedia]
    var stats: GameStats?
    var howLongToBeat: [HowLongToBeatEntry]
    var achievements: [Achievement]
    var reviews: [Review]
    var reviewCount: Int
    var similar: [Game]
    var controllerSupport: ControllerSupport?
    var languages: [GameLanguage]
    var protonDb: ProtonDbRating?
    var requirements: SystemRequirements?
    var regions: [GameRegion]
    var fetchedAt: Int64
}

struct CatalogueUnlock: Sendable, Equatable {
    var at: Int64?
    var souvenirUrl: String?
}

/// One card-stats request shared by every caller; `stats` runs apart from the callers so one of
/// them leaving doesn't cancel it for the rest (Kotlin's `scope.async`).
final class CatalogueCardStatsEntry: Sendable {
    let expiresAt: Int64
    let stats: Task<Result<GameStats, any Error>, Never>
    let backedOff: Bool

    init(expiresAt: Int64, stats: Task<Result<GameStats, any Error>, Never>, backedOff: Bool = false) {
        self.expiresAt = expiresAt
        self.stats = stats
        self.backedOff = backedOff
    }
}

/// Kotlin's access-ordered `LinkedHashMap` with `removeEldestEntry`: reads and writes both count as use.
struct CatalogueCardStatsCache: Sendable {
    private var entries: [String: CatalogueCardStatsEntry] = [:]
    /// Least recently used first.
    private var order: [String] = []

    private mutating func touch(_ key: String) {
        if let index = order.firstIndex(of: key) { order.remove(at: index) }
        order.append(key)
    }

    mutating func get(_ key: String) -> CatalogueCardStatsEntry? {
        guard let entry = entries[key] else { return nil }
        touch(key)
        return entry
    }

    mutating func put(_ key: String, _ entry: CatalogueCardStatsEntry) {
        entries[key] = entry
        touch(key)
        if entries.count > catalogueCardStatsCacheSize, let eldest = order.first {
            order.removeFirst()
            entries[eldest] = nil
        }
    }

    mutating func remove(_ key: String) {
        entries[key] = nil
        order.removeAll { $0 == key }
    }
}

/// The lists "surprise me" draws from, shuffled once and dealt in order.
///
/// An actor, with the lock Kotlin's `Mutex` gives: a second caller waits for the first to finish
/// loading instead of loading again.
actor CatalogueSurpriseDeck {
    private var pool: [String] = []
    private var index = 0
    private var listsLoaded = 0
    private var locked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    private func lock() async {
        if locked {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            locked = true
        }
    }

    private func unlock() {
        if waiters.isEmpty {
            locked = false
        } else {
            waiters.removeFirst().resume()
        }
    }

    /// `load` fetches every list in parallel; a list that failed is nil.
    func next(load: @Sendable () async throws -> [[String]?]) async throws -> String? {
        await lock()
        defer { unlock() }
        if pool.isEmpty || listsLoaded < catalogueSurpriseLists {
            let loaded = try await load().compactMap { $0 }
            if loaded.count > listsLoaded || pool.isEmpty {
                var seen = Set<String>()
                pool = loaded.flatMap { $0 }.filter { seen.insert($0).inserted }.shuffled()
                listsLoaded = loaded.count
                index = 0
            }
        }
        if pool.isEmpty { return nil }
        if index >= pool.count {
            pool = pool.shuffled()
            index = 0
        }
        defer { index += 1 }
        return "steam:\(pool[index])"
    }
}

/// Everything the repository remembers while the app runs.
final class CatalogueState: Sendable {
    let details = Mutex<[String: CatalogueRemoteDetails]>([:])
    let unlocks = Mutex<[String: [String: CatalogueUnlock]]>([:])
    /// Every review loaded this session, so a thread opens without another request.
    let knownReviews = Mutex<[String: Review]>([:])
    let updatedReviews = ValueBroadcast<[String: Review]>([:])
    let removedReviews = ValueBroadcast<Set<String>>([])
    let filterOptions = Mutex<[String: [CatalogueFilterOption]]>([:])
    let classicsFilters = Mutex<CatalogueFiltersDTO?>(nil)
    let cardStats = Mutex(CatalogueCardStatsCache())
    let surprise = CatalogueSurpriseDeck()

    func forgetAccount() {
        details.withLock { $0.removeAll() }
        unlocks.withLock { $0.removeAll() }
        knownReviews.withLock { $0.removeAll() }
        updatedReviews.send([:])
    }
}

/// A flag a `@Sendable` closure can raise.
final class CatalogueFlag: Sendable {
    private let state = Mutex(false)
    func raise() { state.withLock { $0 = true } }
    var isRaised: Bool { state.withLock { $0 } }
}

// MARK: - Offline copies

/// The response body as the API sent it. The wire DTOs only decode, so the offline copy keeps the
/// bytes and goes back through the same decoder as a fresh response.
struct CatalogueSavedBody: Codable, Sendable {
    let data: Data
}

private let nullBody = Data("null".utf8)

/// The body decoded as `T`; nil for an empty or `null` body (Retrofit's `Dto?`).
func catalogueDecode<T: Decodable>(_ data: Data, as type: T.Type, request: HTTPRequest) throws -> T? {
    if data.isEmpty || data == nullBody { return nil }
    do {
        return try HydraJSON.decoder().decode(T.self, from: data)
    } catch {
        throw APIError.decoding("\(request.method.rawValue) \(request.path): \(error)")
    }
}

/// An achievement as saved offline: `AchievementDTO` after Steam's hidden descriptions were merged in.
struct CatalogueSavedAchievement: Codable, Sendable {
    struct SetInfo: Codable, Sendable {
        let id: Int64
        let name: String?
        let order: Int?
    }

    let name: String
    let displayName: String
    let description: String?
    let icon: String?
    let icongray: String?
    let hidden: Bool?
    let points: Int?
    let globalUnlockPercentage: Double?
    let set: SetInfo?

    init(_ dto: AchievementDTO) {
        name = dto.name
        displayName = dto.displayName
        description = dto.description
        icon = dto.icon
        icongray = dto.icongray
        hidden = dto.hidden
        points = dto.points
        globalUnlockPercentage = dto.globalUnlockPercentage
        set = dto.set.map { SetInfo(id: $0.id, name: $0.name, order: $0.order) }
    }

    var dto: AchievementDTO {
        AchievementDTO(
            name: name,
            displayName: displayName,
            description: description,
            icon: icon,
            icongray: icongray,
            hidden: hidden,
            points: points,
            globalUnlockPercentage: globalUnlockPercentage,
            set: set.map { AchievementSetDTO(id: $0.id, name: $0.name, order: $0.order) }
        )
    }
}

// MARK: - Requests the offline copies need

/// The API calls whose answers are saved for offline use, as `HTTPRequest`s: the wire DTOs only
/// decode, so `HydraAPI`'s typed methods can't hand back the bytes to save. Each mirrors the
/// `HydraAPI` method of the same name, path and query.
enum CatalogueRequests {
    static func featured(language: String) -> HTTPRequest {
        HTTPRequest(.get, "catalogue/featured", query: .query(.q("language", language)))
    }

    static func catalogue(category: String, take: Int, skip: Int) -> HTTPRequest {
        HTTPRequest(.get, "catalogue/\(category.segment)", query: .query(.q("take", take), .q("skip", skip)))
    }

    static func assets(shop: String, objectId: String) -> HTTPRequest {
        HTTPRequest(.get, "games/\(shop.segment)/\(objectId.segment)/assets")
    }

    static func appDetails(objectId: String, language: String, baseURL: URL) -> HTTPRequest {
        HTTPRequest(
            .get, "api/appdetails",
            query: .query(.q("appids", objectId), .q("l", language), .q("cc", "us")),
            baseURL: baseURL
        )
    }

    static func shopDetails(shop: String, objectId: String, language: String) -> HTTPRequest {
        HTTPRequest(.get, "games/\(shop.segment)/\(objectId.segment)/shop-details", query: .query(.q("language", language)))
    }

    static func epicShopDetails(objectId: String, language: String) -> HTTPRequest {
        HTTPRequest(.get, "games/epic/\(objectId.segment)/shop-details", query: .query(.q("language", language)))
    }

    static func stats(shop: String, objectId: String) -> HTTPRequest {
        HTTPRequest(.get, "games/\(shop.segment)/\(objectId.segment)/stats")
    }

    static func howLongToBeat(shop: String, objectId: String) -> HTTPRequest {
        HTTPRequest(.get, "games/\(shop.segment)/\(objectId.segment)/how-long-to-beat")
    }

    static func protonDb(shop: String, objectId: String) -> HTTPRequest {
        HTTPRequest(.get, "games/\(shop.segment)/\(objectId.segment)/protondb")
    }

    static func reviews(shop: String, objectId: String, sortBy: String, take: Int = 20, skip: Int = 0) -> HTTPRequest {
        HTTPRequest(
            .get, "games/\(shop.segment)/\(objectId.segment)/reviews",
            query: .query(.q("sortBy", sortBy), .q("take", take), .q("skip", skip))
        )
    }

    static func similar(shop: String, objectId: String, take: Int = 9) -> HTTPRequest {
        HTTPRequest(.get, "catalogue/\(shop.segment)/\(objectId.segment)/similar", query: .query(.q("take", take)))
    }

    static func shopDetailsBatch(shop: String, objectId: String, language: String) throws -> HTTPRequest {
        try HTTPRequest.json(
            .post, "games/shop-details",
            body: ShopDetailsBatchRequestDTO(shop: shop, objectIds: [objectId], language: language)
        )
    }

    static func unlockedAchievements(userId: String, shop: String, objectId: String, language: String) -> HTTPRequest {
        HTTPRequest(
            .get, "users/\(userId.segment)/games/achievements",
            query: .query(.q("shop", shop), .q("objectId", objectId), .q("language", language))
        )
    }
}

extension String {
    /// One path segment, percent-encoded like Retrofit's `@Path`.
    fileprivate var segment: String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove("/")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }

    /// Kotlin's `substringBefore(':')`: the whole string when there is no colon.
    var catalogueShop: String { substringBefore(":") }

    /// Kotlin's `substringAfter(':')`: the whole string when there is no colon.
    var catalogueObjectId: String {
        guard let colon = firstIndex(of: ":") else { return self }
        return String(self[index(after: colon)...])
    }
}

// MARK: - Concurrency helpers

private enum CatalogueTimeout<T: Sendable>: Sendable {
    case finished(T?)
    case timedOut
}

/// Kotlin's `withTimeoutOrNull`: `body`'s value, or nil if it takes longer than `millis`.
func catalogueWithTimeout<T: Sendable>(
    millis: Int,
    _ body: @escaping @Sendable () async throws -> T?
) async throws -> T? {
    try await withThrowingTaskGroup(of: CatalogueTimeout<T>.self) { group in
        group.addTask { .finished(try await body()) }
        group.addTask {
            try await Task.sleep(for: .milliseconds(millis))
            return .timedOut
        }
        defer { group.cancelAll() }
        guard let first = try await group.next() else { return nil }
        switch first {
        case let .finished(value): return value
        case .timedOut: return nil
        }
    }
}

/// A stream whose work runs in a task of its own, cancelled when the consumer stops listening.
func catalogueStream<T: Sendable>(
    _ body: @escaping @Sendable (AsyncThrowingStream<T, any Error>.Continuation) async throws -> Void
) -> AsyncThrowingStream<T, any Error> {
    AsyncThrowingStream { continuation in
        let task = Task {
            do {
                try await body(continuation)
                continuation.finish()
            } catch is CancellationError {
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}

/// Kotlin's `Throwable.isNotFound()`: unknown to the API (400 or 404) or to the repository.
func catalogueIsNotFound(_ error: any Error) -> Bool {
    if error is NotFoundError { return true }
    if case let .http(status, _) = error as? APIError { return status == 400 || status == 404 }
    return false
}
