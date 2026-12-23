import Testing
import HydraData
import HydraModel
@testable import GameFeature

@MainActor
@Suite struct CloudNoteTests {
    @Test func anAccountWithoutCloudSeesTheNote() async {
        let screens = await Screens(member: false)
        #expect(await screens.settle(on: true))
    }

    @Test(arguments: [0, 2]) func theUnlockedCountDoesNotMatter(unlocked: Int) async {
        let screens = await Screens(member: false, unlocked: unlocked)
        #expect(await screens.settle(on: true))
    }

    @Test func anAccountWithCloudNeverSeesTheNote() async {
        let screens = await Screens(member: true)
        #expect(await screens.neverShowTheNote())
    }

    @Test func nothingShowsUntilTheAccountIsKnown() async {
        let screens = await Screens(member: nil)
        #expect(await screens.neverShowTheNote())

        screens.cloud.setActive(false)
        #expect(await screens.settle(on: true))
    }

    @Test func signingOutRemovesTheNote() async {
        let screens = await Screens(member: false)
        #expect(await screens.settle(on: true))

        screens.cloud.setActive(nil)
        #expect(await screens.settle(on: false))
    }

    @Test func gamesOutsideTheLibraryHaveNoNote() async {
        let screens = await Screens(member: false, inLibrary: false)
        #expect(await screens.neverShowTheNote())
    }

    @Test func gamesWithoutAchievementsHaveNoNote() async {
        let screens = await Screens(member: false, total: 0)
        #expect(await screens.neverShowTheNote())
    }

    @Test func cloudBecomingActiveRemovesTheNote() async {
        let screens = await Screens(member: false)
        #expect(await screens.settle(on: true))

        screens.cloud.setActive(true)
        #expect(await screens.settle(on: false))
    }
}

@MainActor
private final class Screens {
    let cloud: FakeCloudRepository
    private let achievements: AchievementsViewModel
    private let game: GameViewModel

    init(member: Bool?, inLibrary: Bool = true, total: Int = 2, unlocked: Int = 1) async {
        let list = (0..<total).map {
            Achievement(id: "\($0)", name: "\($0)", description: nil, iconUrl: "", lockedIconUrl: nil, points: 10, unlockedAt: $0 < unlocked ? 100 : nil)
        }
        let catalogue = FixtureCatalogueRepository(details: .value(SubpageFixtures.details(inLibrary: inLibrary, achievements: list)))
        let dependencies = HydraDependencies.fake()
        cloud = FakeCloudRepository(active: member)
        achievements = AchievementsViewModel(
            gameId: SubpageFixtures.game.id, catalogue: catalogue, library: dependencies.library,
            displayPreferences: dependencies.displayPreferences, cloud: cloud
        )
        game = GameViewModel(
            gameId: SubpageFixtures.game.id, fromSurprise: false, catalogue: catalogue, library: dependencies.library,
            networkMonitor: dependencies.networkMonitor, screenshots: dependencies.screenshots,
            displayPreferences: dependencies.displayPreferences, cloud: cloud
        )
        achievements.followMembership()
        await achievements.loadDetails()
        game.start()
        _ = await eventually { self.game.uiState.details != nil }
    }

    private var notes: [Bool] {
        guard case let .success(page) = achievements.uiState else { return [] }
        return [page.showCloudNote, game.showCloudNote]
    }

    func settle(on shown: Bool) async -> Bool {
        await eventually { self.notes == [shown, shown] }
    }

    func neverShowTheNote() async -> Bool {
        let appeared = await eventually(timeout: .milliseconds(100)) { self.notes.contains(true) }
        return !appeared && notes == [false, false]
    }
}
