import Testing
import HydraModel
@testable import GameFeature

// Android's AchievementSectionsTest, plus the sorts, sets and search it leaves to the screen.

private func achievement(
    _ id: String,
    points: Int?,
    unlockedAt: Int64? = nil,
    hidden: Bool = false,
    rarity: Double? = nil,
    set: AchievementSet? = nil
) -> Achievement {
    Achievement(id: id, name: id, description: nil, iconUrl: "", lockedIconUrl: nil, points: points, rarityPercent: rarity, unlockedAt: unlockedAt, hidden: hidden, set: set)
}

private func progress(total: Int, unlocked: Int) -> AchievementProgress {
    AchievementProgress(total: total, unlocked: unlocked, hidden: 0, points: 0, maxPoints: 0, latest: nil)
}

/// Game order: arsenal, equipped, bonded, claimed, woven.
private let achievements = [
    achievement("arsenal", points: 1_540),
    achievement("equipped", points: 30, unlockedAt: 100),
    achievement("bonded", points: 920, hidden: true),
    achievement("claimed", points: 210, unlockedAt: 300),
    achievement("woven", points: 1_210),
]

@Suite struct AchievementSectionsTests {
    @Test func unownedGamesGetOneListInGameOrder() {
        let sections = sectionsOf(achievements, inLibrary: false, filter: .unlocked, sorts: [:])

        #expect(sections.map(\.kind) == [.all])
        #expect(sections[0].achievements.map(\.id) == achievements.map(\.id))
    }

    @Test func ownedGamesSplitRecentUnlocksFromEasiestLocked() {
        let sections = sectionsOf(achievements, inLibrary: true, filter: .all, sorts: [:])

        #expect(sections.map(\.kind) == [.unlocked, .locked])
        #expect(sections[0].achievements.map(\.id) == ["claimed", "equipped"])
        #expect(sections[1].achievements.map(\.id) == ["bonded", "woven", "arsenal"])
    }

    @Test func filtersKeepTheirSectionEvenWhenEmpty() {
        let nothingUnlocked = achievements.map { var copy = $0; copy.unlockedAt = nil; return copy }

        let all = sectionsOf(nothingUnlocked, inLibrary: true, filter: .all, sorts: [:])
        let unlocked = sectionsOf(nothingUnlocked, inLibrary: true, filter: .unlocked, sorts: [:])

        #expect(all.map(\.kind) == [.locked])
        #expect(unlocked.count == 1)
        #expect(unlocked[0].achievements.isEmpty)
    }

    @Test func sortsOutsideASectionsOptionsFallBackToItsDefault() {
        let sections = sectionsOf(achievements, inLibrary: true, filter: .locked, sorts: [.locked: .recent])

        #expect(sections.count == 1)
        #expect(sections[0].sort == .fewestPoints)
    }

    @Test func progressCountsPointsAndTheLatestUnlock() {
        let progress = progressOf(achievements)

        #expect(progress.total == 5)
        #expect(progress.unlocked == 2)
        #expect(progress.hidden == 1)
        #expect(progress.points == 240)
        #expect(progress.maxPoints == 3_910)
        #expect(progress.latest?.id == "claimed")
    }

    @Test func pointSortsBreakTiesInGameOrder() {
        let tied = [achievement("b", points: 10), achievement("a", points: 10), achievement("c", points: 50)]

        let most = sectionsOf(tied, inLibrary: false, filter: .all, sorts: [.all: .mostPoints])
        let fewest = sectionsOf(tied, inLibrary: false, filter: .all, sorts: [.all: .fewestPoints])

        #expect(most[0].achievements.map(\.id) == ["c", "b", "a"])
        #expect(fewest[0].achievements.map(\.id) == ["b", "a", "c"])
    }

    @Test func raritySortsUseThePlayerShareWhenThereIsOne() {
        let rated = [
            achievement("common", points: 10, rarity: 80),
            achievement("rare", points: 900, rarity: 2),
            achievement("middle", points: 50, rarity: 40),
        ]

        let rare = sectionsOf(rated, inLibrary: false, filter: .all, sorts: [.all: .mostRare])
        let common = sectionsOf(rated, inLibrary: false, filter: .all, sorts: [.all: .mostCommon])

        #expect(rare[0].achievements.map(\.id) == ["rare", "middle", "common"])
        #expect(common[0].achievements.map(\.id) == ["common", "middle", "rare"])
    }

    @Test func raritySortsFallBackToPointsWithoutPlayerShares() {
        let sections = sectionsOf(achievements, inLibrary: false, filter: .all, sorts: [.all: .mostRare])

        #expect(sections[0].achievements.map(\.id) == ["arsenal", "woven", "bonded", "claimed", "equipped"])
    }

    @Test func percentRoundsButNeverReadsAsDoneOrNone() {
        #expect(percentOf(progress(total: 200, unlocked: 1)) == 1)
        #expect(percentOf(progress(total: 200, unlocked: 199)) == 99)
        #expect(percentOf(progress(total: 4, unlocked: 1)) == 25)
        #expect(percentOf(progress(total: 4, unlocked: 0)) == 0)
        #expect(percentOf(progress(total: 4, unlocked: 4)) == 100)
    }

    @Test func setsGroupInTheirOrderWithLooseAchievementsLast() {
        let base = AchievementSet(id: 1, name: nil, order: 0)
        let dlc = AchievementSet(id: 2, name: "DLC", order: 1)
        let grouped = [
            achievement("d1", points: 1, unlockedAt: 5, set: dlc),
            achievement("loose", points: 1),
            achievement("b1", points: 1, set: base),
            achievement("b2", points: 1, unlockedAt: 9, set: base),
        ]

        let sets = setsOf(grouped)

        #expect(sets.map { $0.set?.id } == [1, 2, nil])
        #expect(sets.map(\.unlocked) == [1, 1, 0])
        #expect(sets.map(\.total) == [2, 1, 1])
        #expect(setName(base) == "Base game")
        #expect(setName(dlc) == "DLC")
        #expect(setName(nil) == "Other")
    }

    @Test func searchIgnoresCaseAndAccentsAndSkipsConcealedDescriptions() {
        #expect(matchesSearch("POKEMON", name: "Pokémon Master", description: nil, concealed: false))
        #expect(matchesSearch("gwent", name: "Card Collector", description: "Collect every Gwent card", concealed: false))
        #expect(!matchesSearch("gwent", name: "Card Collector", description: "Collect every Gwent card", concealed: true))
        #expect(!matchesSearch("gwent", name: "Hidden", description: nil, concealed: false))
    }
}
