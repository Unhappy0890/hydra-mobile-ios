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

/// The tabs, each with its own NavigationStack (`TabNavigation` holds the rules). iOS conventions
/// over Android's: the bar stays on pushed screens (screens that must hide it, chat and
/// full-screen media, do so themselves with `.toolbarVisibility(.hidden, for: .tabBar)`), there is
/// no "back returns to Home", and tapping the selected tab pops it to its root. See the "Tab bar
/// spec" artboard. Android's `HydraMainContent` + `HydraTabsShell`.
///
/// Debug states (`-HydraOpen`): `shell.toast` shows a toast with an action.
struct TabShell: View {
    let dependencies: HydraDependencies
    let model: AppShellModel

    @State private var navigation = TabNavigation()
    /// The selected tab, kept when iOS ends the app in the background (Android's `rememberSaveable`).
    @SceneStorage("hydra.tab") private var savedTab = AppTab.home.rawValue
    @State private var toast: Toast?
    @State private var bannerHeight: CGFloat = 0
    /// Each tab's bottom safe area (the tab bar's included while it shows) and the window's.
    @State private var contentBottom: [AppTab: CGFloat] = [:]
    @State private var windowBottom: CGFloat = 0
    @Environment(\.screen) private var screen
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
            .badge(friendsBadge)
            // Only while leaderboards are on (Android's `destinations`).
            if model.tabs.contains(.ranking) {
                Tab("Ranking", systemImage: "trophy", value: AppTab.ranking) {
                    stack(.ranking) { LeaderboardsScreen(dependencies: dependencies) }
                }
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                stack(.settings) { SettingsScreen(dependencies: dependencies) }
            }
        }
        .tint(HydraColors.muted)
        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.bottom) { windowBottom = $0 }
        .tabBarMinimizeBehavior(.onScrollDown)
        // Android's CloudGiftPrompt sits above the tabs: an unclaimed gift asks once, on any tab.
        .cloudGiftPrompt(dependencies: dependencies)
        .overlay(alignment: .bottom) {
            OfflineBanner(isVisible: model.offline)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { bannerHeight = $0 }
                .padding(.bottom, insets.banner)
                .allowsHitTesting(false)
                // Android's banner stays put behind the keyboard rather than riding over the composer.
                .ignoresSafeArea(.keyboard)
                .animation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion), value: insets)
        }
        .overlay(alignment: .bottom) {
            // Toasts stack on the offline banner while it shows (Android's `bottomInset + bannerHeight`).
            ToastHost(toast: $toast, bottomInset: insets.toast + (model.offline ? bannerHeight : 0))
                .animation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion), value: model.offline)
                .animation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion), value: insets)
        }
        .environment(\.selectTab, SelectTabAction { navigation.show($0) })
        .environment(\.navigate, NavigateAction { route in navigation.push(route, on: navigation.tab) })
        .environment(\.account, AccountAccess(signedIn: model.signedIn, requestSignIn: { model.requestSignIn() }))
        .environment(\.toast, ToastAction { toast = $0 })
        .environment(\.isOffline, model.offline)
        .environment(\.notificationsBadge, model.notificationsBadge)
        .environment(\.displayPreferences, model.displayPreferences)
        .environment(\.hydraAPIURL, dependencies.environment.apiURL)
        // Android reports the shown back-stack entry: the tab on the tabs, else the route on top.
        .onChange(of: navigation.shown, initial: true) { screen(Self.screenName(navigation.shown)) }
        .onChange(of: navigation.tab) { savedTab = navigation.tab.rawValue }
        .onChange(of: push?.pending, initial: true) {
            if let pending = push?.pending { open(pending) }
        }
        .onAppear {
            #if DEBUG
            // Fake runs are for screenshots: each launch starts where its arguments say.
            if UserDefaults.standard.bool(forKey: "HydraFakes") { return }
            #endif
            if let saved = AppTab(rawValue: savedTab) { navigation.restore(saved, in: model.tabs) }
        }
        .onChange(of: model.tabs, initial: true) { keepSelection() }
        .onChange(of: model.tabsKnown) { keepSelection() }
        // Android's `LifecycleStartEffect`: on screen from start to stop. An inactive app (Control
        // Center, the app switcher) still counts, as a started activity does.
        .onChange(of: scenePhase != .background, initial: true) { _, foreground in model.setForeground(foreground) }
        .onDisappear { model.setForeground(false) }
        .task {
            #if DEBUG
            // Fake runs are for screenshots: no system permission alert over them.
            if UserDefaults.standard.bool(forKey: "HydraFakes") { return }
            #endif
            await push?.notificationPermissionEffect()
        }
        // Android's HydraAppViewModel: every arriving friend message plays the chat sound.
        .task {
            let sound = ChatMessageSound()
            for await _ in dependencies.chat.incomingMessages() { sound.play() }
        }
        #if DEBUG
        .task {
            if let (debugTab, route) = DebugRoutes.requested { navigation.reset(tab: debugTab, route: route) }
            if UserDefaults.standard.string(forKey: "HydraOpen") == "shell.toast" {
                toast = Toast("Added to your library", style: .success, action: Toast.Action("Undo") {})
            }
        }
        #endif
    }

    /// On the tab bar while the selected tab shows it, else on the safe area (Android's `bottomInset`).
    private var insets: ShellInsets {
        ShellInsets.resting(contentBottom: contentBottom[navigation.tab] ?? windowBottom, windowBottom: windowBottom)
    }

    private var friendsBadge: Text? {
        let count = model.friendsBadge
        return AppShellModel.badgeText(count).map { Text($0).accessibilityLabel(AppShellModel.badgeAccessibilityLabel(count)) }
    }

    private static func screenName(_ shown: TabNavigation.Shown) -> String {
        shown.route.map(RouteDestination.screenName(for:)) ?? shown.tab.rawValue
    }

    private func keepSelection() {
        navigation.keepSelection(in: model.tabs, known: model.tabsKnown)
    }

    /// A tapped push: its screen on top of what shows. Android's `PushNavigationEffect`.
    private func open(_ pending: PushCenter.Pending) {
        navigation.open(pending.target.route, on: navigation.tab)
        push?.consume(pending)
    }

    private var selection: Binding<AppTab> {
        Binding(get: { navigation.tab }, set: { navigation.tapTab($0) })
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
        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.bottom) { contentBottom[tab] = $0 }
        .environment(\.navigate, NavigateAction { route in navigation.push(route, on: tab) })
        .environment(\.tabReselect, navigation.reselect(tab))
        .environment(\.stack, StackAction(
            replaceTop: { route in navigation.replaceTop(route, on: tab) },
            backOrPush: { matches, route in navigation.back(on: tab, to: matches, orPush: route) }
        ))
    }

    /// A `NavigationLink(value:)` push goes through the same settle gate as `navigate`.
    private func path(for tab: AppTab) -> Binding<[AppRoute]> {
        Binding(get: { navigation.path(tab) }, set: { navigation.setPath($0, on: tab) })
    }
}

/// One shared-transition namespace per tab stack, for the avatar and search-header zooms.
private struct TransitionScope<Content: View>: View {
    @Namespace private var namespace
    @ViewBuilder let content: Content
    var body: some View { content.environment(\.sharedTransitionNamespace, namespace) }
}
