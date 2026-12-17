import Testing
@testable import HydraUI

@Suite struct AppRouteTests {
    @Test func routesAreHashableValues() {
        let routes: Set<AppRoute> = [.game(gameId: "steam:1"), .game(gameId: "steam:1"), .search]
        #expect(routes.count == 2)
    }

    @Test func tabsKeepAndroidOrder() {
        #expect(AppTab.allCases == [.home, .library, .friends, .ranking, .settings])
    }
}
