import CloudFeature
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
    @State private var reselects: [AppTab: TabReselect] = [:]
    @State private var settle = NavigationSettleGate()
    @Environment(\.screen) private var screen
    @Environment(PushCenter.self) private var push: PushCenter?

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
        // Android's CloudGiftPrompt sits above the tabs: an unclaimed gift asks once, on any tab.
        .cloudGiftPrompt(dependencies: dependencies)
        .overlay(alignment: .bottom) { ToastHost(toast: $toast) }
        .environment(\.selectTab, SelectTabAction { tab = $0 })
        .environment(\.navigate, NavigateAction { route in push(route, on: tab) })
        .environment(\.account, AccountAccess(signedIn: model.signedIn, requestSignIn: { model.requestSignIn() }))
        .environment(\.toast, ToastAction { toast = $0 })
        .environment(\.isOffline, model.offline)
        .environment(\.displayPreferences, model.displayPreferences)
        .environment(\.hydraAPIURL, dependencies.environment.apiURL)
        // Android reports the shown back-stack entry: the tab on the tabs, else the route on top.
        .onChange(of: shownScreen, initial: true) { screen(shownScreen.name) }
        .onChange(of: push?.pending, initial: true) {
            if let pending = push?.pending { open(pending) }
        }
        .task {
            #if DEBUG
            // Fake runs are for screenshots: no system permission alert over them.
            if UserDefaults.standard.bool(forKey: "HydraFakes") { return }
            #endif
            await push?.notificationPermissionEffect()
        }
        #if DEBUG
        .task {
            if let (debugTab, route) = DebugRoutes.requested {
                tab = debugTab
                paths[debugTab] = route.map { [$0] } ?? []
            }
        }
        #endif
    }

    /// What's on screen: the selected tab's top route, or its root. A new value for every push
    /// and pop, so the same screen twice in a row (game to game) is two screen views.
    private struct ShownScreen: Equatable {
        let tab: AppTab
        let depth: Int
        let route: AppRoute?

        var name: String { route.map(RouteDestination.screenName(for:)) ?? tab.rawValue }
    }

    private var shownScreen: ShownScreen {
        let path = paths[tab] ?? []
        return ShownScreen(tab: tab, depth: path.count, route: path.last)
    }

    /// A tapped push: its screen on its tab's stack. Android's `PushNavigationEffect`.
    private func open(_ pending: PushCenter.Pending) {
        let (destination, route) = pending.target.destination
        tab = destination
        var path = paths[destination] ?? []
        if !(pending.target.singleTop && path.last == route) { path.append(route) }
        paths[destination] = path
        push?.consume(pending)
    }

    /// Reselecting the current tab pops it to its root; reselecting a tab already at its root
    /// scrolls it to the top (Android's `LocalTabReselects`).
    private var selection: Binding<AppTab> {
        Binding(
            get: { tab },
            set: { newValue in
                guard newValue == tab else { tab = newValue; return }
                if paths[newValue, default: []].isEmpty {
                    reselects[newValue] = (reselects[newValue] ?? TabReselect()).next()
                } else {
                    paths[newValue] = []
                }
            }
        )
    }

    /// A push, unless one just happened: a double tap opens one screen, as Android's `navigateOnce`.
    private func push(_ route: AppRoute, on tab: AppTab) {
        guard settle.shouldPush() else { return }
        paths[tab, default: []].append(route)
    }

    private func stack(_ tab: AppTab, @ViewBuilder root: () -> some View) -> some View {
        TransitionScope {
            NavigationStack(path: path(for: tab)) {
                root()
                    .navigationDestination(for: AppRoute.self) { route in
                        RouteDestination(route: route, dependencies: dependencies)
                    }
            }
        }
        .environment(\.navigate, NavigateAction { route in push(route, on: tab) })
        .environment(\.tabReselect, reselects[tab] ?? TabReselect())
        .environment(\.stack, StackAction(
            replaceTop: { route in
                var path = paths[tab] ?? []
                if !path.isEmpty { path.removeLast() }
                path.append(route)
                paths[tab] = path
            },
            backOrPush: { matches, route in
                let path = paths[tab] ?? []
                // The screen under the top one; the tab's root when only one is pushed (no route).
                if path.count >= 2, matches(path[path.count - 2]) {
                    paths[tab] = Array(path.dropLast())
                } else {
                    push(route, on: tab)
                }
            }
        ))
    }

    /// A `NavigationLink(value:)` push goes through the same settle gate as `navigate`.
    private func path(for tab: AppTab) -> Binding<[AppRoute]> {
        Binding(get: { paths[tab] ?? [] }, set: { new in
            if NavigationSettleGate.isPush(from: paths[tab] ?? [], to: new), !settle.shouldPush() { return }
            paths[tab] = new
        })
    }
}

/// One shared-transition namespace per tab stack, for the avatar and search-header zooms.
private struct TransitionScope<Content: View>: View {
    @Namespace private var namespace
    @ViewBuilder let content: Content
    var body: some View { content.environment(\.sharedTransitionNamespace, namespace) }
}
