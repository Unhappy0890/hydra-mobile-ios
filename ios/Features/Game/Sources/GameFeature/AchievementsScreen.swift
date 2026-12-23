import SwiftUI
import HydraData
import HydraDesign
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug): `achievements.search`, `achievements.unlocked`,
/// `achievements.locked`, `achievements.souvenir`, `achievements.scrolled`; add
/// `subpages.fixtures,` in front for richer sample data (sets, spoilers, souvenirs).
public struct AchievementsScreen: View {
    @State private var model: AchievementsViewModel
    /// The filter, sorts, reveals and query, kept when iOS ends the app (Android's `SavedStateHandle`).
    @RouteSaved("achievements") private var saved: AchievementsSavedState?
    @Environment(\.account) private var account
    @Environment(\.toast) private var toast
    @Environment(\.signInSnackbar) private var promptSignIn

    public init(gameId: String, dependencies: HydraDependencies) {
        #if DEBUG
        let dependencies = dependencies.withDebugFixtures()
        #endif
        _model = State(initialValue: AchievementsViewModel(
            gameId: gameId,
            catalogue: dependencies.catalogue,
            library: dependencies.library,
            displayPreferences: dependencies.displayPreferences,
            cloud: dependencies.cloud
        ))
    }

    public var body: some View {
        AchievementsContent(model: model, onAddToLibrary: addToLibrary)
            .task(id: model.attempt) {
                model.restore(saved)
                await model.loadDetails()
            }
            .task { await model.observePreferences() }
            .onAppear { model.followMembership() }
            .onChange(of: model.savedState) { _, state in saved = state }
    }

    private func addToLibrary() {
        guard account.signedIn else { return promptSignIn(String(localized: "Sign in to add games to your library", bundle: #bundle)) }
        model.addToLibrary()
        HydraHaptics.success()
        let model = model
        toast(Toast(String(localized: "Added to your library", bundle: #bundle), style: .success, action: Toast.Action(String(localized: "Undo", bundle: #bundle)) { model.removeFromLibrary() }))
    }
}
