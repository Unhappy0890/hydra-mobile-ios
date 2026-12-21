import Foundation
import HydraModel
import Testing
@testable import HydraData

@Suite struct PreferencesRepositoriesTests {
    private let store = InMemoryKeyValueStore()

    // MARK: Display preferences

    @Test func displayPreferencesStartFromAndroidsDefaults() {
        #expect(PreferencesDisplayRepository(store: store).currentPreferences == DisplayPreferences())
        let defaults = DisplayPreferences()
        #expect(defaults.libraryFavoritesFirst)
        #expect(defaults.usageAnalytics)
        #expect(defaults.autoplayTrailers == .wifiOnly)
        #expect(defaults.leaderboardPeriod == .week)
        #expect(defaults.leaderboardScope == .global)
        #expect(defaults.appIcon == .default)
    }

    @Test func displayPreferencesAreSavedAndStreamed() async {
        let repository = PreferencesDisplayRepository(store: store)
        var updates = repository.preferences.makeAsyncIterator()
        #expect(await updates.next() == DisplayPreferences())

        repository.setLibrarySort("playtime")
        #expect(await updates.next()?.librarySort == "playtime")

        repository.setLibraryView("list")
        repository.setShowHiddenAchievementDescriptions(true)
        repository.setHideCommunityScreenshots(true)
        repository.dismissReviewPrompt(at: 1_700_000_000_000)
        repository.setLibraryFavoritesFirst(false)
        repository.setHideClassicsBookmark(true)
        repository.setClassicsUseHeroLayout(true)
        repository.setAutoplayTrailers(.always)
        repository.setDisableMatureContentAlert(true)
        repository.setLeaderboardFilters(period: .allTime, scope: .friends)
        repository.setUsageAnalytics(false)
        repository.setAppIcon(.graphite)

        let expected = DisplayPreferences(
            librarySort: "playtime",
            libraryView: "list",
            showHiddenAchievementDescriptions: true,
            hideCommunityScreenshots: true,
            reviewPromptDismissedAt: 1_700_000_000_000,
            libraryFavoritesFirst: false,
            hideClassicsBookmark: true,
            classicsUseHeroLayout: true,
            autoplayTrailers: .always,
            disableMatureContentAlert: true,
            leaderboardPeriod: .allTime,
            leaderboardScope: .friends,
            usageAnalytics: false,
            appIcon: .graphite
        )
        #expect(repository.currentPreferences == expected)
        // The next launch reads them back.
        #expect(PreferencesDisplayRepository(store: store).currentPreferences == expected)
    }

    @Test func unknownStoredValuesFallBackToTheDefaults() {
        store.set("Sometimes", forKey: "hydra_display.autoplay_trailers_mode")
        store.set("decade", forKey: "hydra_display.leaderboard_period")
        store.set("Retired", forKey: "hydra_display.app_icon")
        let preferences = PreferencesDisplayRepository(store: store).currentPreferences
        #expect(preferences.autoplayTrailers == .wifiOnly)
        #expect(preferences.leaderboardPeriod == .week)
        #expect(preferences.appIcon == .default)
    }

    @Test func souvenirNoticesAreKeptPerUser() {
        let repository = PreferencesDisplayRepository(store: store)
        #expect(repository.acknowledgedSouvenirNotice(userId: "Us000001") == nil)
        repository.acknowledgeSouvenirNotice(userId: "Us000001", visibility: "FRIENDS")
        #expect(repository.acknowledgedSouvenirNotice(userId: "Us000001") == "FRIENDS")
        #expect(repository.acknowledgedSouvenirNotice(userId: "Us000002") == nil)
    }

    // MARK: Catalogue search history

    @Test func searchesAreTrimmedLowercasedAndNewestFirst() async {
        let repository = PreferencesSearchHistoryRepository(store: store)
        await repository.add("  Hades ")
        await repository.add("Celeste")
        await repository.add("HADES")
        await repository.add("   ")
        #expect(await repository.recentSearches.first { _ in true } == ["hades", "celeste"])
    }

    @Test func searchHistoryKeepsTheTenNewestAndSurvivesARestart() async {
        let repository = PreferencesSearchHistoryRepository(store: store)
        for index in 1...12 { await repository.add("game \(index)") }
        let expected = (3...12).reversed().map { "game \($0)" }
        #expect(await repository.recentSearches.first { _ in true } == expected)
        #expect(await PreferencesSearchHistoryRepository(store: store).recentSearches.first { _ in true } == expected)
    }

    @Test func searchesCanBeRemovedAndCleared() async {
        let repository = PreferencesSearchHistoryRepository(store: store)
        await repository.add("hades")
        await repository.add("celeste")
        await repository.remove("hades")
        #expect(await repository.recentSearches.first { _ in true } == ["celeste"])
        await repository.clear()
        #expect(await repository.recentSearches.first { _ in true } == [])
        #expect(await PreferencesSearchHistoryRepository(store: store).recentSearches.first { _ in true } == [])
    }

    // MARK: Library search history

    @Test func librarySearchesKeepTheirCaseAndReplaceOtherCases() async {
        let repository = PreferencesLibrarySearchHistoryRepository(store: store)
        await repository.add(" Hades ")
        await repository.add("Celeste")
        await repository.add("hades")
        #expect(await repository.recentSearches.first { _ in true } == ["hades", "Celeste"])
    }

    @Test func librarySearchesAreKeptApartFromCatalogueOnes() async {
        let library = PreferencesLibrarySearchHistoryRepository(store: store)
        let catalogue = PreferencesSearchHistoryRepository(store: store)
        await library.add("Hades")
        for index in 1...11 { await library.add("Game \(index)") }
        #expect(await library.recentSearches.first { _ in true }?.count == 10)
        #expect(await catalogue.recentSearches.first { _ in true } == [])
        await library.remove("Game 11")
        await library.clear()
        #expect(await PreferencesLibrarySearchHistoryRepository(store: store).recentSearches.first { _ in true } == [])
    }

    // MARK: Onboarding

    @Test func onboardingIsCompletedOnceAndResetOnSignOut() async {
        let repository = PreferencesOnboardingRepository(store: store)
        var completed = repository.completed.makeAsyncIterator()
        #expect(await completed.next() == false)

        await repository.complete()
        #expect(await completed.next() == true)
        #expect(await PreferencesOnboardingRepository(store: store).completed.first { _ in true } == true)

        await repository.reset()
        #expect(await completed.next() == false)
        #expect(await PreferencesOnboardingRepository(store: store).completed.first { _ in true } == false)
    }
}
