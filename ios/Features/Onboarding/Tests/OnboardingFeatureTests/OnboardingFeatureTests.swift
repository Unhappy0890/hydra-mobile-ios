import Foundation
import Metal
import simd
import Testing
import HydraData
import HydraModel
import HydraUI
@testable import OnboardingFeature

@MainActor @Suite struct OnboardingViewModelTests {
    @Test func startLoadsHotGamesAndClassics() async {
        let games = (0..<30).map { Self.game("steam:\($0)") }
        let classics = (0..<15).map { Self.game("launchbox:\($0)") }
        let model = OnboardingViewModel(
            hotGames: hotGames(games.map { CatalogueEntry(game: $0, inLibrary: false) }),
            classics: { classics },
            session: FakeSessionRepository(signedIn: false),
            onFinished: {}
        )

        await model.start()

        #expect(model.state.games.map(\.id) == games.prefix(19).map(\.id))
        #expect(model.state.classics.map(\.id) == classics.prefix(10).map(\.id))
    }

    @Test func showcaseDropsUtilitiesRepeatsAdultAndCoverlessGamesAndCapsAt19() {
        let tool = Self.game("steam:993090", genres: ["utilities"])
        let adult = Game(id: "steam:666", title: "adult", coverUrl: "https://cdn/666.jpg", isAdultOnly: true)
        let coverless = Self.game("steam:777", cover: " ")
        let games = [Self.game("steam:1"), tool, adult, coverless, Self.game("steam:1"), Self.game("steam:2")]
            + (3..<40).map { Self.game("steam:\($0)") }

        let showcase = OnboardingViewModel.showcase(games.map { CatalogueEntry(game: $0, inLibrary: false) })

        #expect(showcase.count == 19)
        #expect(showcase.prefix(3).map(\.id) == ["steam:1", "steam:2", "steam:3"])
        #expect(!showcase.contains { [tool.id, adult.id, coverless.id].contains($0.id) })
    }

    @Test func aFailingCatalogueLeavesTheStageEmpty() async {
        let model = OnboardingViewModel(
            hotGames: hotGames(nil),
            classics: { throw URLError(.notConnectedToInternet) },
            session: FakeSessionRepository(signedIn: false),
            onFinished: {}
        )

        await model.start()

        #expect(model.state.games.isEmpty)
        #expect(model.state.classics.isEmpty)
    }

    @Test func slowClassicsAreLeftOutAfterTheGrace() async {
        let slowLoad = CancellationProbe()
        let model = OnboardingViewModel(
            hotGames: hotGames([CatalogueEntry(game: Self.game("steam:1"), inLibrary: false)]),
            classics: {
                do {
                    try await Task.sleep(for: .seconds(60))
                } catch {
                    await slowLoad.markCancelled()
                    throw error
                }
                return [Self.game("launchbox:1")]
            },
            classicsGrace: .milliseconds(20),
            session: FakeSessionRepository(signedIn: false),
            onFinished: {}
        )

        await model.start()

        #expect(await slowLoad.cancelled)
        #expect(model.state.games.count == 1)
        #expect(model.state.classics.isEmpty)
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

    static func model(onFinished: @escaping @MainActor () -> Void) -> OnboardingViewModel {
        OnboardingViewModel(
            hotGames: hotGames([]),
            classics: { [] },
            session: FakeSessionRepository(signedIn: false),
            onFinished: onFinished
        )
    }

    nonisolated static func game(_ id: String, genres: [String] = ["Action"], cover: String? = nil) -> Game {
        Game(id: id, title: id, coverUrl: cover ?? "https://cdn/\(id)/library_600x900_2x.jpg", genres: genres)
    }
}

@Suite struct OnboardingMotionTests {
    @Test func progressClampsToItsWindow() {
        #expect(progress(-10, 0, 100) == 0)
        #expect(progress(50, 0, 100) == 0.5)
        #expect(progress(500, 0, 100) == 1)
    }

    @Test func trackHoldsItsEndsAndPassesThroughItsStops() {
        let lift = Track(Ease.stage, (0, 0), (0.3, -14), (0.55, 0), (0.75, -3), (1, 0))
        #expect(lift.at(-1) == 0)
        #expect(lift.at(0.3) == -14)
        #expect(lift.at(0.75) == -3)
        #expect(lift.at(2) == 0)
        #expect(lift.at(0.15) < 0 && lift.at(0.15) > -14)
    }

    @Test func everyEaseIsSolvableRightUpToItsEnd() {
        for easing in [Ease.stage, Ease.standard, Ease.inOut, Ease.out] {
            for step in 9_990...10_000 {
                let value = easing(Double(step) / 10_000)
                #expect(value.isFinite && value >= 0.99 && value <= 1.0001)
            }
        }
    }

    @MainActor @Test func theClockCapsLongFramesAndMarksTheSplashEnd() {
        let clock = StageClock(time: 0)
        clock.advance(by: 2_000)
        #expect(clock.time == StageClock.maxFrame)
        while clock.time + 16 < Splash.end { clock.advance(by: 16) }
        #expect(!clock.splashDone)
        clock.advance(by: 16)
        #expect(clock.splashDone)
        clock.finishSplash()
        #expect(clock.time == Splash.gone)
        #expect(StageClock(time: Splash.gone).splashDone)
    }

    @Test func theTunnelDrainsOutRightAtTheHandOff() {
        let start = TunnelUniforms(width: 100, height: 200, ratio: 2, seconds: 0)
        #expect(start.reveal == -1.4)
        #expect(start.drain == -4)
        #expect(abs(TunnelUniforms(width: 100, height: 200, ratio: 2, seconds: 1.2).reveal - 6) < 1e-5)
        #expect(TunnelUniforms(width: 100, height: 200, ratio: 2, seconds: TunnelUniforms.drainStart).drain == -4)
        let handOff = (Splash.end - Splash.tunnelStart) / 1_000
        #expect(abs(TunnelUniforms(width: 100, height: 200, ratio: 2, seconds: handOff).drain - 2) < 1e-5)
        #expect(TunnelUniforms(width: 100, height: 200, ratio: 2, seconds: handOff + 0.8).drain
            == TunnelUniforms(width: 100, height: 200, ratio: 2, seconds: handOff).drain)
        #expect(start.center == SIMD2(50, Float(200 * Splash.center)))
    }

    @Test func slowFramesHalveTheTunnelResolutionDownToHalfAPixel() {
        var ratio = PixelRatio(screenScale: 3)
        #expect(ratio.value == 2)
        var now = 0.0
        ratio.frame(at: now)
        for _ in 0..<PixelRatio.slowFramesToDrop {
            now += 0.05
            ratio.frame(at: now)
        }
        #expect(ratio.value == 1)
        for _ in 0..<20 {
            now += 0.05
            ratio.frame(at: now)
        }
        #expect(ratio.value == PixelRatio.min)
        var smooth = PixelRatio(screenScale: 2)
        for frame in 0..<60 { smooth.frame(at: Double(frame) / 60) }
        #expect(smooth.value == 2)
    }

    @Test func theTunnelShaderCompiles() async throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let library = try await TunnelShader.library(on: device)
        #expect(library.makeFunction(name: "tunnelVertex") != nil)
        #expect(library.makeFunction(name: "tunnelFragment") != nil)
    }

    @Test func hydraOpenStatesOpenTheirStep() {
        #expect(OnboardingDebug.open("onboarding.step1") == OnboardingDebug(step: 1))
        #expect(OnboardingDebug.open("onboarding.step3") == OnboardingDebug(step: 3))
        #expect(OnboardingDebug.open("onboarding.signInFailed") == OnboardingDebug(step: 3, note: .failed))
        #expect(OnboardingDebug.open("onboarding.returning") == OnboardingDebug(step: 3, note: .returning))
        #expect(OnboardingDebug.open("onboarding.splash1800") == OnboardingDebug(clock: 1_800))
        #expect(OnboardingDebug.open("onboarding.splash3600") == OnboardingDebug(step: 1, clock: 3_600))
        #expect(OnboardingDebug.open("onboarding.step4") == OnboardingDebug())
        #expect(OnboardingDebug.open("search.filter") == OnboardingDebug())
        #expect(OnboardingDebug.open(nil) == OnboardingDebug())
    }

    @Test func theMarkKeepsAndroidsShape() {
        let bounds = HydraMark.body.boundingRect
        #expect(abs(bounds.width - HydraMark.width) < 1)
        #expect(abs(bounds.height - HydraMark.height) < 1)
    }
}

@Suite struct OnboardingStageTests {
    @Test func aPhoneWithRoomGetsTheStage() {
        let frame = StageFrame(width: 402, barTop: 62, panelTop: 436)
        #expect(frame.isRoomy)
        #expect(frame.scale > 0.8 && frame.scale <= StageFrame.maxScale)
        #expect(frame.stageTop >= 62 + 44)
        #expect(frame.stageTop + frame.height <= 436 + 10 + 0.001)
    }

    @Test func withoutRoomTheStageAndWallAreSkipped() {
        let frame = StageFrame(width: 375, barTop: 20, panelTop: 160)
        #expect(!frame.isRoomy)
        #expect(StageFrame(width: 150, barTop: 20, panelTop: 600).scale < StageFrame.minScale)
    }

    @Test func theStageNeverGrowsPastItsLimit() {
        #expect(StageFrame(width: 1_024, barTop: 24, panelTop: 1_000).scale == StageFrame.maxScale)
    }

    @Test func theWallPutsThreeLargeCoversFirstAndFillsEveryOtherCell() {
        let games = (0..<19).map { OnboardingViewModelTests.game("steam:\($0)") }
        let classics = (0..<10).map { OnboardingViewModelTests.game("launchbox:\($0)") }
        let wall = Wall(games: games, classics: classics)

        #expect(wall.large.map(\.game.id) == ["steam:0", "launchbox:0", "steam:1"])
        var covered = 0
        for row in 0..<Wall.grid {
            for column in 0..<Wall.grid {
                if wall.isCovered(column: column, row: row) {
                    covered += 1
                } else {
                    #expect(wall.cover(column: column, row: row) != nil)
                }
            }
        }
        #expect(covered == Wall.largeTiles.count * 4)
        #expect(wall.covers.count == 3 + games.count + classics.count)
    }

    @Test func theWallFallsBackToGamesWithoutClassicsAndStaysEmptyWithoutGames() {
        let games = (0..<5).map { OnboardingViewModelTests.game("steam:\($0)") }
        #expect(Wall(games: games, classics: []).large.map(\.game.id) == ["steam:0", "steam:2", "steam:1"])
        #expect(Wall(games: Array(games.prefix(2)), classics: []).large.isEmpty)
        let empty = Wall(games: [], classics: [])
        #expect(empty.covers.isEmpty)
        #expect(empty.cover(column: 7, row: 7) == nil)
    }

    @Test func theWallHasTilesForTheWholeScreenThroughAFullScroll() {
        let size = CGSize(width: 402, height: 874)
        let frame = StageFrame(width: size.width, barTop: 62, panelTop: 436)
        let wall = Wall(games: (0..<19).map { OnboardingViewModelTests.game("steam:\($0)") }, classics: [])
        let tiles = WallGeometry.tiles(wall: wall, frame: frame, size: size)
        let projection = WallGeometry.projection(frame: frame, size: size, zoom: 1)
        for scroll in stride(from: 0.0, through: WallGeometry.period, by: WallGeometry.period / 8) {
            for point in [CGPoint(x: 1, y: 1), CGPoint(x: size.width - 1, y: 1), CGPoint(x: 1, y: 430), CGPoint(x: size.width - 1, y: 430)] {
                let inverse = projection.inverse * SIMD3(Double(point.x), Double(point.y), 1)
                let wallPoint = CGPoint(x: inverse.x / inverse.z, y: inverse.y / inverse.z + scroll)
                let hit = tiles.contains { $0.rect.insetBy(dx: -WallGeometry.gap, dy: -WallGeometry.gap).contains(wallPoint) }
                #expect(hit, "No tile under \(point) after scrolling \(scroll)")
            }
        }
    }

    @Test func chipsKeepClearOfTheStageEdges() {
        let chip = CGSize(width: 132, height: 42)
        let bounds = Orbit.chipBounds(avatar: CGPoint(x: 210, y: 0), chip: chip)
        #expect(bounds.maxX <= StageFrame.stageWidth / 2 - Orbit.chipSpace + 0.001)
        #expect(abs(bounds.minY - Orbit.chipTop) < 1e-9)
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

private actor CancellationProbe {
    private(set) var cancelled = false

    func markCancelled() {
        cancelled = true
    }
}
