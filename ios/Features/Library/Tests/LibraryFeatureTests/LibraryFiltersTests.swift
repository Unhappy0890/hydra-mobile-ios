import Testing
import ImageIO
import UIKit
import UniformTypeIdentifiers
import HydraModel
import HydraUI
@testable import LibraryFeature

/// The desktop library's filter and sort rules.
struct LibraryFiltersTests {
    private static func game(
        _ title: String, shop: String = "steam", playtime: Int = 0, lastPlayed: Int64? = nil, unlocked: Int = 0,
        total: Int = 0, favorite: Bool = false, collections: Set<String> = [], steamImport: Bool = false,
        epicImport: Bool = false, platform: String? = nil
    ) -> LibraryGame {
        LibraryGame(
            game: Game(id: "\(shop):\(title)", title: title, coverUrl: ""), playtimeMinutes: playtime, lastPlayedAt: lastPlayed,
            achievementsUnlocked: unlocked, achievementsTotal: total, isFavorite: favorite, collectionIds: collections,
            platform: platform, hasSteamImport: steamImport, hasEpicImport: epicImport
        )
    }

    static let hades = game("Hades", playtime: 2520, lastPlayed: 300, unlocked: 49, total: 49, favorite: true, steamImport: true)
    static let celeste = game("Celeste", playtime: 45, lastPlayed: 900, unlocked: 4, total: 32, collections: ["c1"])
    static let outerWilds = game("Outer Wilds", unlocked: 0, total: 31)
    static let balatro = game("Balatro", playtime: 600, lastPlayed: 900)
    static let patapon = game("Patapon", shop: "launchbox", playtime: 90, platform: "Sony PSP")
    static let shadow = game("Shadow of the Colossus", shop: "launchbox", platform: "Sony Playstation 2")
    static let alanWake = game("Alan Wake 2", shop: "epic", playtime: 570, epicImport: true)
    /// An Epic game played through Hydra but no longer in the linked Epic library.
    static let fortnite = game("Fortnite", shop: "epic", playtime: 30)
    static let library = [hades, celeste, outerWilds, balatro, patapon, shadow]

    private func titles(_ filters: LibraryFilters, _ games: [LibraryGame] = library) -> [String] {
        games.filterAndSort(filters).map(\.game.title)
    }

    @Test func categoriesSplitPcSteamEpicAndClassics() {
        let games = Self.library + [Self.alanWake, Self.fortnite]
        #expect(titles(LibraryFilters(), games).count == 8)
        #expect(titles(LibraryFilters(category: .pc), games) == ["Alan Wake 2", "Balatro", "Celeste", "Fortnite", "Hades", "Outer Wilds"])
        #expect(titles(LibraryFilters(category: .pc, sources: [.steam]), games) == ["Hades"])
        // Like the desktop's Epic source: imported from the linked Epic library, not just any Epic game.
        #expect(titles(LibraryFilters(category: .pc, sources: [.epic]), games) == ["Alan Wake 2"])
        #expect(titles(LibraryFilters(sources: [.steam]), games) == ["Hades", "Patapon", "Shadow of the Colossus"])
        #expect(titles(LibraryFilters(category: .classics), games) == ["Patapon", "Shadow of the Colossus"])
    }

    @Test func consolesOnlyNarrowClassics() {
        let psp: Set<String> = ["Sony PSP"]
        #expect(titles(LibraryFilters(category: .classics, consoles: psp)) == ["Patapon"])
        // In All, PC games stay while classics narrow to the picked consoles.
        #expect(titles(LibraryFilters(consoles: psp)) == ["Balatro", "Celeste", "Hades", "Outer Wilds", "Patapon"])
        #expect(Self.library.consoles() == ["Sony Playstation 2", "Sony PSP"])
    }

    @Test func collectionsFilterByFavoritesOrMembership() {
        #expect(titles(LibraryFilters(collection: .favorites)) == ["Hades"])
        #expect(titles(LibraryFilters(collection: .custom(id: "c1", name: "Road trip"))) == ["Celeste"])
    }

    @Test func searchIsFuzzyAndIgnoresAccentsAndCase() {
        #expect(fuzzyMatches("Hollow Knight", "hk"))
        #expect(fuzzyMatches("Pokémon Emerald", "POKEMON"))
        #expect(fuzzyMatches("Shadow of the Colossus", "ho"))
        #expect(!fuzzyMatches("Hades", "sh"))
        #expect(titles(LibraryFilters(query: "outw")) == ["Outer Wilds"])
    }

    @Test func searchSuggestsRecentSearchesAndGamesFromTwoCharacters() {
        func suggestions(_ query: String) -> LibrarySuggestions {
            LibrarySuggestions(state: LibraryUiState(
                query: query, sort: .titleDesc, allGames: Self.library, recentSearches: ["hades", "Alan", "celeste", "patapon"]
            ))
        }
        #expect(suggestions(" ").recents == ["hades", "Alan", "celeste"])
        #expect(suggestions(" ").games.isEmpty)
        #expect(suggestions("A").recents == ["hades", "Alan", "patapon"])
        #expect(suggestions("a").games.isEmpty)
        #expect(suggestions("la ").recents == ["Alan"])
        #expect(suggestions("la").games.map(\.game.title) == ["Balatro"])
        #expect(suggestions("es").games.map(\.game.title) == ["Shadow of the Colossus", "Outer Wilds", "Hades"])
        #expect(suggestions("zz").isEmpty)
    }

    @Test func sortsFollowTheDesktop() {
        #expect(titles(LibraryFilters(sort: .titleAsc)) == ["Balatro", "Celeste", "Hades", "Outer Wilds", "Patapon", "Shadow of the Colossus"])
        #expect(titles(LibraryFilters(sort: .titleDesc)).first == "Shadow of the Colossus")
        // Latest first, ties A–Z, never played last.
        #expect(titles(LibraryFilters(sort: .recentlyPlayed)) == ["Balatro", "Celeste", "Hades", "Outer Wilds", "Patapon", "Shadow of the Colossus"])
        #expect(titles(LibraryFilters(sort: .mostPlayed)).prefix(4) == ["Hades", "Balatro", "Patapon", "Celeste"])
        // Highest ratio first; games without achievements go last.
        #expect(titles(LibraryFilters(sort: .achievements)).prefix(4) == ["Hades", "Celeste", "Outer Wilds", "Balatro"])
    }

    @Test func customSortFollowsTheCollectionPositions() {
        var first = Self.hades
        first.collectionIds = ["c1"]
        first.collectionPositions = ["c1": 1]
        var second = Self.celeste
        second.collectionPositions = ["c1": 0]
        let filters = LibraryFilters(collection: .custom(id: "c1", name: "Mix"), sort: .custom)
        #expect(titles(filters, [first, second]) == ["Celeste", "Hades"])
    }

    @Test func favoritesFirstKeepsTheSortInsideEachGroup() {
        #expect(titles(LibraryFilters(favoritesFirst: true)).first == "Hades")
        #expect(titles(LibraryFilters(favoritesFirst: true)).dropFirst().first == "Balatro")
    }

    @Test func columnsFollowTheDesktopBreakpoints() {
        #expect(libraryColumns(.compact, width: 390) == 3)
        #expect(libraryColumns(.grid, width: 390) == 2)
        #expect(libraryColumns(.large, width: 390) == 1)
        #expect(libraryColumns(.compact, width: 1000) == 5)
        #expect(libraryColumns(.grid, width: 1000) == 4)
        #expect(libraryColumns(.large, width: 1000) == 2)
        #expect(libraryColumns(.compact, width: 1300) == 7)
    }

    @Test func consoleBadgesMatchTheDesktop() {
        #expect(classicsBadgeLabel(platform: "Sony Playstation 2") == "PS2")
        #expect(classicsBadgeLabel(platform: "Sony PSP") == "PSP")
        #expect(classicsBadgeLabel(platform: "Sony Playstation") == "PS")
        #expect(classicsBadgeLabel(platform: "Nintendo GameCube") == "GC")
        #expect(classicsBadgeLabel(platform: "Nintendo Wii") == "Wii")
        #expect(classicsBadgeLabel(platform: "Nintendo Game Boy Advance") == "GBA")
        #expect(classicsBadgeLabel(platform: "Super Nintendo Entertainment System") == "SNES")
        #expect(classicsBadgeLabel(platform: "Sega Genesis") == nil)
    }
}

/// A picked artwork goes up typed by its own bytes, whatever the picker says it is.
struct ArtworkUploadTests {
    @Test func acceptedFormatsGoUpAsTheyAre() throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10])
        let gif = Data("GIF89a....".utf8)
        let webp = Data("RIFF\u{0}\u{0}\u{0}\u{0}WEBPVP8 ".utf8)
        for (data, mime) in [(png, "image/png"), (jpeg, "image/jpeg"), (gif, "image/gif"), (webp, "image/webp")] {
            let body = try #require(artworkUpload(data))
            #expect(body.bytes == data)
            #expect(body.mimeType == mime)
        }
    }

    @Test func otherPicturesAreRedrawnAsJPEG() throws {
        // A TIFF stands in for HEIC and RAW: readable, but not a format the API takes.
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.tiff.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(picture.cgImage), nil)
        #expect(CGImageDestinationFinalize(destination))

        let body = try #require(artworkUpload(data as Data))
        #expect(body.mimeType == "image/jpeg")
        #expect(body.bytes.starts(with: [0xFF, 0xD8, 0xFF]))
    }

    @Test func unreadableBytesAreRefused() {
        #expect(artworkUpload(Data([1, 2, 3, 4])) == nil)
        #expect(artworkUpload(Data()) == nil)
    }
}
