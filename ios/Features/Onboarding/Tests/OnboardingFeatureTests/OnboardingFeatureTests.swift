import Foundation
import Testing
import HydraData
import HydraModel
import HydraUI
@testable import OnboardingFeature

// Android's feature/onboarding has no unit tests; these cover the view model's port (the ready
// gate, the showcase list, sign-in outcomes) and the intro's timing maths.

@MainActor @Suite struct OnboardingViewModelTests {
    @Test func startLoadsHotGamesAndWarmsTheSplashCovers() async {
        let games = (0..<30).map { Self.game("steam:\($0)") }
        let warmed = Recorder<[String]>()
        let model = OnboardingViewModel(
            catalogue: FakeCatalogueRepository(games: games),
            session: FakeSessionRepository(signedIn: false),
            onFinished: {},
            warmCovers: { await warmed.append($0) }
        )

        await model.start()

        #expect(model.state.games.map(\.id) == games.prefix(21).map(\.id))
        #expect(model.state.ready)
        #expect(await warmed.values == [games.prefix(12).map(\.thumbnailUrl)])
    }

    @Test func showcaseDropsUtilitiesAndRepeatsAndCapsAt21() {
        let tool = Self.game("steam:993090", genres: ["utilities"])
        let games = [Self.game("steam:1"), tool, Self.game("steam:1"), Self.game("steam:2")]
            + (3..<40).map { Self.game("steam:\($0)") }

        let showcase = OnboardingViewModel.showcase(games.map { CatalogueEntry(game: $0, inLibrary: false) })

        #expect(showcase.count == 21)
        #expect(showcase.prefix(3).map(\.id) == ["steam:1", "steam:2", "steam:3"])
        #expect(!showcase.contains { $0.id == tool.id })
    }

    @Test func aFailingCatalogueStillLetsTheSplashStart() async {
        let model = OnboardingViewModel(
            hotGames: hotGames(nil),
            session: FakeSessionRepository(signedIn: false),
            onFinished: {},
            warmCovers: { _ in }
        )

        await model.start()

        #expect(model.state.games.isEmpty)
        #expect(model.state.ready)
    }

    @Test func theSplashStopsWaitingForSlowCovers() async throws {
        let model = OnboardingViewModel(
            hotGames: hotGames([CatalogueEntry(game: Self.game("steam:1"), inLibrary: false)]),
            session: FakeSessionRepository(signedIn: false),
            onFinished: {},
            readyTimeout: .milliseconds(20),
            warmCovers: { _ in try? await Task.sleep(for: .seconds(60)) }
        )

        let loading = Task { await model.start() }
        for _ in 0..<200 where !model.state.ready {
            try await Task.sleep(for: .milliseconds(10))
        }

        #expect(model.state.ready)
        #expect(model.state.games.count == 1)
        loading.cancel()
    }

    @Test func signingInFinishesOnboarding() async {
        var finished = 0
        let model = Self.model { finished += 1 }
        let presenter = SignInPresenter(
            session: FakeSessionRepository(signedIn: false),
            authenticator: StubAuthenticator(.success(URL(string: "hydralauncher://auth?payload=abc")!))
        )

        await model.signIn(using: presenter)

        #expect(finished == 1)
        #expect(!model.state.signInFailed)
        // As Android's sheet, which stays up until the app has left onboarding: the pager stays
        // locked and the note says it's returning.
        #expect(model.state.signInOpen)
        #expect(model.returning)
    }

    @Test func signingInFinishesOnboardingOnce() async {
        var finished = 0
        let model = Self.model { finished += 1 }
        let session = FakeSessionRepository(signedIn: false)
        let callback = URL(string: "hydralauncher://auth?payload=abc")!
        let first = SignInPresenter(session: session, authenticator: StubAuthenticator(.success(callback)))
        await model.signIn(using: first)

        // A tap on Sign in before the app has moved on opens nothing and finishes nothing again.
        let pending = PendingAuthenticator()
        await model.signIn(using: SignInPresenter(session: session, authenticator: pending))

        #expect(finished == 1)
        #expect(pending.presentations == 0)
    }

    @Test func closingTheSignInPageStaysOnTheLastStep() async {
        var finished = 0
        let model = Self.model { finished += 1 }
        let presenter = SignInPresenter(
            session: FakeSessionRepository(signedIn: false),
            authenticator: StubAuthenticator(.failure(CancellationError()))
        )

        await model.signIn(using: presenter)

        #expect(finished == 0)
        #expect(!model.state.signInOpen)
        #expect(!model.state.signInFailed)
    }

    @Test func aFailedSignInShowsTheErrorUntilTheNextTry() async {
        var finished = 0
        let model = Self.model { finished += 1 }
        let failing = SignInPresenter(
            session: FakeSessionRepository(signedIn: false),
            // Not the auth callback: the session can't read it.
            authenticator: StubAuthenticator(.success(URL(string: "hydralauncher://update-account")!))
        )

        await model.signIn(using: failing)

        #expect(finished == 0)
        #expect(model.state.signInFailed)
        #expect(!model.state.signInOpen)

        let pending = PendingAuthenticator()
        let retry = SignInPresenter(session: FakeSessionRepository(signedIn: false), authenticator: pending)
        let attempt = Task { await model.signIn(using: retry) }
        await pending.waitUntilPresented()

        // Opening the page again clears the error, as Android's `openSignIn`.
        #expect(model.state.signInOpen)
        #expect(!model.state.signInFailed)

        // A second tap while the page is up does nothing.
        await model.signIn(using: retry)
        #expect(pending.presentations == 1)

        pending.finish(.success(URL(string: "hydralauncher://auth?payload=abc")!))
        await attempt.value
        #expect(finished == 1)
    }

    @Test func withoutAPresenterNothingOpens() async {
        let model = Self.model {}

        await model.signIn(using: nil)

        #expect(!model.state.signInOpen)
    }

    @Test func theNoteNamesTheSignInHost() {
        #expect(Self.model {}.signInHost == "auth-staging.hydralauncher.gg")
    }

    @Test func thumbnailsUseThePlainSteamArt() {
        let game = Self.game("steam:1", cover: "https://cdn/steam/apps/1/library_600x900_2x.jpg")
        #expect(game.thumbnailUrl == "https://cdn/steam/apps/1/library_600x900.jpg")
        #expect(Self.game("launchbox:1", cover: "https://images/a.jpg").thumbnailUrl == "https://images/a.jpg")
    }

    // MARK: Helpers

    static func model(onFinished: @escaping @MainActor () -> Void) -> OnboardingViewModel {
        OnboardingViewModel(
            hotGames: hotGames([]),
            session: FakeSessionRepository(signedIn: false),
            onFinished: onFinished,
            warmCovers: { _ in }
        )
    }

    static func game(_ id: String, genres: [String] = ["Action"], cover: String? = nil) -> Game {
        Game(id: id, title: id, coverUrl: cover ?? "https://cdn/\(id)/library_600x900_2x.jpg", genres: genres)
    }
}

@Suite struct OnboardingMotionTests {
    @Test func progressClampsToItsWindow() {
        #expect(progress(-10, 0, 100) == 0)
        #expect(progress(50, 0, 100) == 0.5)
        #expect(progress(500, 0, 100) == 1)
    }

    @Test func bobFloatsUpAndBackOncePerPeriod() {
        #expect(abs(bob(0, period: 1_000, phase: 0, amplitude: 12)) < 1e-9)
        #expect(abs(bob(500, period: 1_000, phase: 0, amplitude: 12) + 12) < 1e-9)
        #expect(abs(bob(1_000, period: 1_000, phase: 0, amplitude: 12)) < 1e-9)
        // Negative phases wrap like Kotlin's `mod`.
        #expect(abs(bob(0, period: 1_000, phase: -500, amplitude: 12) + 12) < 1e-9)
    }

    @Test func pingPongGoesThereAndBack() {
        #expect(abs(pingPong(0, halfPeriod: 1_000)) < 1e-9)
        #expect(abs(pingPong(1_000, halfPeriod: 1_000) - 1) < 1e-9)
        #expect(abs(pingPong(2_000, halfPeriod: 1_000)) < 1e-9)
    }

    @Test func theWarpCurveIsSolvableRightUpToItsEnd() {
        // Compose's solver crashed near 1 on this curve (Android's 58b205f); this one must not.
        for step in 9_990...10_000 {
            let value = Ease.warp(Double(step) / 10_000)
            #expect(value.isFinite && value >= 0.99 && value <= 1)
        }
    }

    @Test func clockRunsFromTheSplashToTheEnd() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        var timeline = OnboardingTimeline(origin: start, introStart: nil, introDone: false, still: false, frozenClock: nil)
        #expect(timeline.clock(at: start + 5) == 0)

        timeline.introStart = start
        #expect(abs(timeline.clock(at: start + 1) - 1_000) < 1e-6)
        #expect(timeline.clock(at: start + 60) == Intro.end)
        #expect(abs(timeline.reveal(at: start + 1) - (1_000 - Intro.splash)) < 1e-6)

        timeline.introDone = true
        #expect(timeline.clock(at: start) == Intro.end)
    }

    @Test func reduceMotionHoldsEverythingStill() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let timeline = OnboardingTimeline(origin: start, introStart: nil, introDone: true, still: true, frozenClock: nil)
        #expect(timeline.time(at: start + 30) == 0)
        #expect(timeline.clock(at: start + 30) == Intro.end)
        #expect(!timeline.animating)
    }

    @Test func theArtScalesToTheScreenWithinLimits() {
        #expect(abs(ArtCanvas.scale(for: CGSize(width: 402, height: 874)) - 874.0 / 915) < 1e-9)
        #expect(ArtCanvas.scale(for: CGSize(width: 200, height: 300)) == 0.7)
        #expect(ArtCanvas.scale(for: CGSize(width: 1_000, height: 2_000)) == 1.2)
    }

    @Test func hydraOpenStatesOpenTheirStep() {
        #expect(OnboardingDebug.open("onboarding.page1") == OnboardingDebug(page: 0, skipIntro: true))
        #expect(OnboardingDebug.open("onboarding.page3") == OnboardingDebug(page: 2, skipIntro: true))
        #expect(OnboardingDebug.open("onboarding.signInFailed") == OnboardingDebug(page: 2, skipIntro: true, note: .failed))
        #expect(OnboardingDebug.open("onboarding.intro1600") == OnboardingDebug(clock: 1_600))
        #expect(OnboardingDebug.open("onboarding.page4") == OnboardingDebug())
        #expect(OnboardingDebug.open("search.filter") == OnboardingDebug())
        #expect(OnboardingDebug.open(nil) == OnboardingDebug())
    }

    @Test func everyPartOfTheMarkCanBeTraced() {
        #expect(HydraMark.parts.count == 11)
        #expect(HydraMark.traceDelays.count == HydraMark.parts.count)
        #expect(HydraMark.lengths.allSatisfy { $0 > 0 })
        // The body is the longest outline; the horns are short enough to trace whole.
        #expect(HydraMark.lengths[6] == HydraMark.lengths.max())
        #expect(HydraMark.lengths[7] < HydraMark.dash)
    }
}

// MARK: - Doubles

/// The hot list, or a failed request when `entries` is nil.
private func hotGames(_ entries: [CatalogueEntry]?) -> @Sendable () -> AsyncThrowingStream<[CatalogueEntry], any Error> {
    {
        AsyncThrowingStream { continuation in
            if let entries {
                continuation.yield(entries)
                continuation.finish()
            } else {
                continuation.finish(throwing: URLError(.notConnectedToInternet))
            }
        }
    }
}

/// Hands back `result` as soon as the page is asked for.
@MainActor private final class StubAuthenticator: WebAuthenticator {
    private let result: Result<URL, any Error>

    init(_ result: Result<URL, any Error>) {
        self.result = result
    }

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        try result.get()
    }
}

/// Keeps the page up until the test calls `finish`.
@MainActor private final class PendingAuthenticator: WebAuthenticator {
    private(set) var presentations = 0
    private var continuation: CheckedContinuation<URL, any Error>?
    private var presented: [CheckedContinuation<Void, Never>] = []

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        presentations += 1
        presented.forEach { $0.resume() }
        presented.removeAll()
        return try await withCheckedThrowingContinuation { continuation = $0 }
    }

    func waitUntilPresented() async {
        if presentations > 0 { return }
        await withCheckedContinuation { presented.append($0) }
    }

    func finish(_ result: Result<URL, any Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }
}

private actor Recorder<Value: Sendable> {
    private(set) var values: [Value] = []

    func append(_ value: Value) {
        values.append(value)
    }
}
