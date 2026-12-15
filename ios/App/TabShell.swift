import SwiftUI
import HydraData
import HydraDesign
import HydraUI
import FriendsFeature
import HomeFeature
import LeaderboardsFeature
import LibraryFeature
import SettingsFeature

/// The five tabs, each with its own NavigationStack. iOS conventions over Android's: the bar stays
/// on pushed screens (screens that must hide it, chat and full-screen media, do so themselves with
/// `.toolbarVisibility(.hidden, for: .tabBar)`), there is no "back returns to Home", and tapping
/// the selected tab pops it to its root. See the "Tab bar spec" artboard.
struct TabShell: View {
    let dependencies: HydraDependencies
    let model: AppModel

    @State private var tab: AppTab = .home
    @State private var paths: [AppTab: [AppRoute]] = [:]
    @State private var toast: Toast?

    var body: some View {
        TabView(selection: selection) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                stack(.home) { HomeScreen(dependencies: dependencies) }
            }
            Tab("Library", systemImage: "square.stack", value: AppTab.library) {
                stack(.library) { LibraryScreen(dependencies: dependencies) }
            }
            Tab("Friends", systemImage: "person.2", value: AppTab.friends) {
                stack(.friends) { FriendsScreen(dependencies: dependencies) }
            }
            .badge(model.friendsBadge)
            Tab("Ranking", systemImage: "trophy", value: AppTab.ranking) {
                stack(.ranking) { LeaderboardsScreen(dependencies: dependencies) }
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                stack(.settings) { SettingsScreen(dependencies: dependencies) }
            }
        }
        .tint(HydraColors.muted)
        .tabBarMinimizeBehavior(.onScrollDown)
        .overlay(alignment: .bottom) { ToastHost(toast: $toast) }
        .environment(\.selectTab, SelectTabAction { tab = $0 })
        .environment(\.account, AccountAccess(signedIn: model.signedIn, requestSignIn: { model.requestSignIn() }))
        .environment(\.toast, ToastAction { toast = $0 })
        .environment(\.isOffline, model.offline)
    }

    /// Reselecting the current tab pops it to its root.
    private var selection: Binding<AppTab> {
        Binding(
            get: { tab },
            set: { newValue in
                if newValue == tab { paths[newValue] = [] } else { tab = newValue }
            }
        )
    }

    private func stack(_ tab: AppTab, @ViewBuilder root: () -> some View) -> some View {
        NavigationStack(path: path(for: tab)) {
            root()
                .navigationDestination(for: AppRoute.self) { route in
                    RouteDestination(route: route, dependencies: dependencies)
                }
        }
        .environment(\.navigate, NavigateAction { route in paths[tab, default: []].append(route) })
    }

    private func path(for tab: AppTab) -> Binding<[AppRoute]> {
        Binding(get: { paths[tab] ?? [] }, set: { paths[tab] = $0 })
    }
}
