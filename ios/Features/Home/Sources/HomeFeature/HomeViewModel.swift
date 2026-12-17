import Foundation
import Observation
import HydraData
import HydraModel

/// Games per catalogue category on Home.
let cataloguePageSize = 12

/// Catalogue section state; the section fails on its own without hiding the rest of Home.
enum CatalogueUiState: Equatable {
    case loading
    case error
    case success([CatalogueEntry])
}

struct HomeUiState: Equatable {
    var me: UserSummary?
    /// True until `/catalogue/featured` answers; the hero hides on error or when nothing is featured.
    var featuredLoading = true
    var featured: Game?
    var recentlyPlayed: [LibraryGame] = []
    var friendsPlaying: [Friend] = []
    var category: CatalogueCategory = .hotNow
    var catalogue: CatalogueUiState = .loading
}

/// Android's `HomeViewModel`: your account, the featured game, what you and your friends play,
/// and one catalogue category at a time.
@MainActor @Observable
final class HomeViewModel {
    private(set) var uiState = HomeUiState()

    @ObservationIgnored private let catalogueRepository: any CatalogueRepository
    @ObservationIgnored private let libraryRepository: any LibraryRepository
    @ObservationIgnored private let friendsRepository: any FriendsRepository
    @ObservationIgnored private let profileRepository: any ProfileRepository

    /// Bumped by "Retry"; re-runs every network section.
    @ObservationIgnored private let retryCount = ValueBroadcast(0)
    /// The category on show and the retry it belongs to: a change of either reloads the catalogue.
    @ObservationIgnored private let catalogueRequest = ValueBroadcast(CatalogueRequest(category: .hotNow, retry: 0))

    private struct CatalogueRequest: Equatable, Sendable {
        var category: CatalogueCategory
        var retry: Int
    }

    // Android's view model outlives Home going under a pushed screen or another tab, and its
    // sections keep their answers. Here `start()` runs again each time Home comes back, so these
    // remember what's on show: the same request isn't loaded again from scratch.
    /// The retry whose featured answer is on show.
    @ObservationIgnored private var featuredShown: Int?
    /// The request whose catalogue answer is on show.
    @ObservationIgnored private var catalogueShown: CatalogueRequest?

    nonisolated static let recentLimit = 8

    init(
        catalogueRepository: any CatalogueRepository,
        libraryRepository: any LibraryRepository,
        friendsRepository: any FriendsRepository,
        profileRepository: any ProfileRepository
    ) {
        self.catalogueRepository = catalogueRepository
        self.libraryRepository = libraryRepository
        self.friendsRepository = friendsRepository
        self.profileRepository = profileRepository
    }

    /// Observes every section until the screen goes away.
    func start() async {
        async let me: Void = observeMe()
        async let recent: Void = observeRecentlyPlayed()
        async let friends: Void = observeFriendsPlaying()
        async let featured: Void = observeFeatured()
        async let catalogue: Void = observeCatalogue()
        _ = await (me, recent, friends, featured, catalogue)
    }

    func selectCategory(_ selected: CatalogueCategory) {
        // Like a `MutableStateFlow`: picking the category on show changes nothing.
        catalogueRequest.update { $0.category = selected }
    }

    func retry() {
        retryCount.update { $0 += 1 }
        catalogueRequest.update { $0.retry += 1 }
    }

    /// Whether `game` made it into the library; throws only when cancelled.
    func addToLibrary(_ game: Game) async throws -> Bool {
        do {
            return try await libraryRepository.addToLibrary(game: game)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return false
        }
    }

    /// The players and rating a catalogue card shows; nil when they can't be loaded.
    func cardStats(gameId: String) async throws -> GameStats? {
        do {
            return try await catalogueRepository.cardStats(gameId: gameId)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return nil
        }
    }

    // MARK: Sections

    private func observeMe() async {
        for await profile in profileRepository.me() {
            uiState.me = profile.user
        }
    }

    private func observeRecentlyPlayed() async {
        for await games in libraryRepository.games() {
            uiState.recentlyPlayed = Self.recentlyPlayed(games)
        }
    }

    private func observeFriendsPlaying() async {
        for await friends in friendsRepository.friends() {
            uiState.friendsPlaying = Self.friendsPlaying(friends)
        }
    }

    private func observeFeatured() async {
        await collectLatest(retryCount.stream()) { [self] retry in
            // Featured answers once; back on Home it stays as it was, until "Retry".
            guard featuredShown != retry else { return }
            uiState.featuredLoading = true
            uiState.featured = nil
            do {
                for try await game in catalogueRepository.featured() {
                    guard !Task.isCancelled else { return }
                    uiState.featuredLoading = false
                    uiState.featured = game
                    featuredShown = retry
                }
            } catch {
                guard !Task.isCancelled else { return }
                uiState.featuredLoading = false
                uiState.featured = nil
                featuredShown = retry
            }
        }
    }

    private func observeCatalogue() async {
        await collectLatest(catalogueRequest.stream()) { [self] request in
            uiState.category = request.category
            let shown = catalogueShown == request
            // An error stays until "Retry", as on Android.
            if shown, uiState.catalogue == .error { return }
            // Back on Home the list is asked for again, since only a live list follows what the
            // library owns, but the cards stay on show meanwhile, and a failure keeps them.
            if !shown { uiState.catalogue = .loading }
            do {
                for try await entries in catalogueRepository.catalogue(category: request.category, take: cataloguePageSize) {
                    guard !Task.isCancelled else { return }
                    uiState.catalogue = .success(entries)
                    catalogueShown = request
                }
            } catch {
                guard !Task.isCancelled, !shown else { return }
                uiState.catalogue = .error
                catalogueShown = request
            }
        }
    }

    // MARK: Rules

    /// Games played at least once, most recent first, at most `recentLimit`.
    nonisolated static func recentlyPlayed(_ games: [LibraryGame]) -> [LibraryGame] {
        let played = games.enumerated().compactMap { index, game in game.lastPlayedAt.map { (index, $0, game) } }
        // Kotlin's `sortedByDescending` is stable: equal times keep the library's order.
        return played
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
            .prefix(recentLimit)
            .map(\.2)
    }

    /// Friends in a game right now.
    nonisolated static func friendsPlaying(_ friends: [Friend]) -> [Friend] {
        friends.filter { $0.presence == .inGame && $0.currentGame != nil }
    }
}

/// Kotlin's `flatMapLatest` + `collect`: runs `body` for each value of `values`, cancelling the
/// run before it. Returns, cancelling the last run, when `values` ends or the caller is cancelled.
@MainActor
func collectLatest<T: Sendable>(_ values: AsyncStream<T>, _ body: @escaping @MainActor @Sendable (T) async -> Void) async {
    var current: Task<Void, Never>?
    for await value in values {
        current?.cancel()
        current = Task { await body(value) }
    }
    current?.cancel()
}
