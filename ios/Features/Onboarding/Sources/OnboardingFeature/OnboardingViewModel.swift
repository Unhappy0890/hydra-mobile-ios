import Foundation
import Observation
import HydraData
import HydraDesign
import HydraModel
import HydraUI

struct OnboardingUiState: Equatable {
    /// Hot games from the public catalogue; their covers float around the intro.
    var games: [Game] = []
    /// Covers are fetched and warmed (or we stopped waiting): the splash can start.
    var ready = false
    /// The hosted sign-in page is up, or its tokens are being stored.
    var signInOpen = false
    var signInFailed = false
}

/// Android's `OnboardingViewModel`. The hosted sign-in goes through HydraUI's `SignInPresenter`
/// (Android's `SignInSheet` web view): it opens the page, catches the callback and stores the
/// tokens, so `isAuthCallback`, `isSignInHost` and `onAuthCallback` live there.
@MainActor @Observable
final class OnboardingViewModel {
    private(set) var state = OnboardingUiState()

    /// The auth page redirected back; tokens are being stored (the presenter's own flag, so it
    /// tracks the real work), or they are and the app is leaving onboarding.
    var returning: Bool {
        finished || state.signInOpen && activePresenter?.returning == true
    }

    /// Signed in and handed to `onFinished`. Android keeps its sheet up, "Returning to Hydra…",
    /// until the app has left onboarding (`complete()` returns first); so does this, and Sign in
    /// can't open again meanwhile, so `onFinished` runs once.
    private(set) var finished = false

    /// The hosted sign-in page, for the "Opens … in a secure window" note.
    let signInURL: URL

    var signInHost: String {
        signInURL.host() ?? ""
    }

    @ObservationIgnored private let hotGames: @Sendable () -> AsyncThrowingStream<[CatalogueEntry], any Error>
    @ObservationIgnored private let onFinished: @MainActor () -> Void
    @ObservationIgnored private let warmCovers: @Sendable ([String]) async -> Void
    @ObservationIgnored private let readyTimeout: Duration
    private var activePresenter: SignInPresenter?

    static let coverCount = 21
    static let splashCovers = 12
    /// Longest the splash waits for covers; past this it starts with whatever has loaded.
    static let defaultReadyTimeout: Duration = .milliseconds(1_200)

    convenience init(
        catalogue: any CatalogueRepository,
        session: any SessionRepository,
        onFinished: @escaping @MainActor () -> Void,
        language: String = DeviceLocale.languageCode,
        readyTimeout: Duration = OnboardingViewModel.defaultReadyTimeout,
        warmCovers: @escaping @Sendable ([String]) async -> Void = OnboardingViewModel.warmInImageCache
    ) {
        self.init(
            hotGames: { catalogue.catalogue(category: .hotNow, take: 24) },
            session: session,
            onFinished: onFinished,
            language: language,
            readyTimeout: readyTimeout,
            warmCovers: warmCovers
        )
    }

    /// `hotGames` is the public catalogue's hot list (`catalogue(category: .hotNow, take: 24)`).
    init(
        hotGames: @escaping @Sendable () -> AsyncThrowingStream<[CatalogueEntry], any Error>,
        session: any SessionRepository,
        onFinished: @escaping @MainActor () -> Void,
        language: String = DeviceLocale.languageCode,
        readyTimeout: Duration = OnboardingViewModel.defaultReadyTimeout,
        warmCovers: @escaping @Sendable ([String]) async -> Void = OnboardingViewModel.warmInImageCache
    ) {
        self.hotGames = hotGames
        self.onFinished = onFinished
        self.readyTimeout = readyTimeout
        self.warmCovers = warmCovers
        signInURL = session.signInURL(language: language)
    }

    /// Fetches the hot games and warms the covers the splash pulls in, then lets the splash
    /// start. It starts anyway after `readyTimeout`.
    func start() async {
        let gate = Task { [weak self, readyTimeout] in
            try? await Task.sleep(for: readyTimeout)
            guard !Task.isCancelled else { return }
            self?.state.ready = true
        }
        defer { gate.cancel() }
        let entries: [CatalogueEntry]
        do {
            entries = try await Self.first(of: hotGames())
        } catch is CancellationError {
            return
        } catch {
            // Android's `runCatching { … }.getOrDefault(emptyList())`: the splash runs without covers.
            entries = []
        }
        let games = Self.showcase(entries)
        state.games = games
        // Warm the covers the splash pulls in so they don't pop in mid-flight.
        await warmCovers(games.prefix(Self.splashCovers).map(\.thumbnailUrl))
        guard !Task.isCancelled else { return }
        gate.cancel()
        state.ready = true
    }

    /// Shows the hosted sign-in page (which also handles sign-up). Signing in finishes onboarding.
    func signIn(using presenter: SignInPresenter?) async {
        guard let presenter, !state.signInOpen, !finished else { return }
        activePresenter = presenter
        state.signInOpen = true
        state.signInFailed = false
        let outcome = await presenter.signIn()
        activePresenter = nil
        switch outcome {
        case .signedIn:
            // The app leaves onboarding (and marks it complete) from here; the page stays locked.
            finished = true
            onFinished()
        case .cancelled:
            state.signInOpen = false
        case .failed:
            state.signInOpen = false
            state.signInFailed = true
        }
    }

    /// The hot list's games for the showcase: no tools such as Lossless Scaling, no repeats, at most 21.
    static func showcase(_ entries: [CatalogueEntry]) -> [Game] {
        var seen = Set<String>()
        return entries
            .map(\.game)
            .filter { game in !game.genres.contains { $0.caseInsensitiveCompare("Utilities") == .orderedSame } }
            .filter { seen.insert($0.id).inserted }
            .prefix(coverCount)
            .map { $0 }
    }

    /// Loads each cover into the shared image cache, all at once; failures are just left out.
    static let warmInImageCache: @Sendable ([String]) async -> Void = { urls in
        await withTaskGroup(of: Void.self) { group in
            for url in urls {
                guard let request = RemoteImageRequest(url) else { continue }
                group.addTask { _ = try? await RemoteImageLoader.shared.image(for: request) }
            }
        }
    }

    /// Kotlin's `Flow.first()`: the first value, or an error when the stream ends without one.
    nonisolated private static func first<T>(of stream: AsyncThrowingStream<T, any Error>) async throws -> T {
        for try await value in stream { return value }
        try Task.checkCancellation()
        throw EmptyStreamError()
    }

    private struct EmptyStreamError: Error {}
}

extension Game {
    /// Steam's 600×900 art has a 2× variant; the plain one is plenty for the small floating covers.
    var thumbnailUrl: String {
        coverUrl.replacingOccurrences(of: "library_600x900_2x.jpg", with: "library_600x900.jpg")
    }
}
