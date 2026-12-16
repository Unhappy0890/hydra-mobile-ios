import SwiftUI
import HydraData
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
///
/// `-HydraOpen` states (Debug): `achievements.search`, `achievements.unlocked`,
/// `achievements.locked`, `achievements.souvenir`, `achievements.scrolled`; add
/// `subpages.fixtures,` in front for richer sample data (sets, spoilers, souvenirs).
public struct AchievementsScreen: View {
    @State private var model: AchievementsViewModel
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
            displayPreferences: dependencies.displayPreferences
        ))
    }

    public var body: some View {
        AchievementsContent(model: model, onAddToLibrary: addToLibrary)
            .task(id: model.attempt) { await model.loadDetails() }
            .task { await model.observePreferences() }
    }

    private func addToLibrary() {
        guard account.signedIn else { return promptSignIn("Sign in to add games to your library") }
        model.addToLibrary()
        let model = model
        toast(Toast("Added to your library", style: .success, action: Toast.Action("Undo") { model.removeFromLibrary() }))
    }
}
