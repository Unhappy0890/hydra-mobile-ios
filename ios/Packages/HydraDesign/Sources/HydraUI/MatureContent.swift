import SwiftUI
import HydraDesign
import HydraModel
import HydraData

// Android's MatureContent.kt. Compose shows its dialog by composing it; SwiftUI presents alerts
// from a modifier, so `MatureContentDialog` / `MatureGameDialog` are `matureContentDialog(…)` /
// `matureGameDialog(…)`, shown while `isPresented` is true. Like Android's (outside taps don't
// dismiss), an alert only closes through its buttons.

extension View {
    /// Asks before showing content not suitable for all ages: Continue or Go back. Each button
    /// should change the state `isPresented` comes from (reveal, or leave).
    public func matureContentDialog(
        isPresented: Bool,
        title: String,
        message: String,
        onContinue: @escaping @MainActor () -> Void,
        onGoBack: @escaping @MainActor () -> Void
    ) -> some View {
        alert(title, isPresented: .constant(isPresented)) {
            Button(String(localized: "Go back", bundle: #bundle), role: .cancel) { onGoBack() }
            Button(String(localized: "Continue", bundle: #bundle)) { onContinue() }
        } message: {
            Text(message)
        }
    }

    /// The game page's mature-content alert.
    public func matureGameDialog(
        isPresented: Bool,
        gameTitle: String,
        onContinue: @escaping @MainActor () -> Void,
        onGoBack: @escaping @MainActor () -> Void
    ) -> some View {
        matureContentDialog(
            isPresented: isPresented,
            title: MatureCopy.gameTitle,
            message: MatureCopy.gameMessage(gameTitle),
            onContinue: onContinue,
            onGoBack: onGoBack
        )
    }

    /// Android's `Modifier.matureCover`: blurs this content `radius` and dims it `dim` while
    /// `active`. Clip the view first so the blur keeps its edges.
    public func matureCover(_ active: Bool, radius: CGFloat, dim: Double) -> some View {
        modifier(MatureCover(active: active, radius: radius, dim: dim))
    }
}

/// Whether adult-only content still needs the person's OK: Android's
/// `isAdultOnly && !display.disableMatureContentAlert && !revealed`.
public func isMatureContentBlocked(adultOnly: Bool, preferences: DisplayPreferences, revealed: Bool) -> Bool {
    adultOnly && !preferences.disableMatureContentAlert && !revealed
}

/// The mature-content copy, for the alerts here and the gallery's.
enum MatureCopy {
    static let gameTitle = String(localized: "This game contains inappropriate content", bundle: #bundle)
    static func gameMessage(_ gameTitle: String) -> String {
        String(localized: "\(gameTitle) contains content that may not be suitable for all ages. Are you sure you want to continue?", bundle: #bundle)
    }

    static let souvenirTitle = String(localized: "This souvenir may contain inappropriate content", bundle: #bundle)
    /// A nil or blank title reads "Unknown game" (Kotlin's `ifBlank`).
    static func souvenirMessage(_ gameTitle: String?) -> String {
        let title = gameTitle.flatMap { isBlank($0) ? nil : $0 } ?? String(localized: "Unknown game", bundle: #bundle)
        return String(localized: "\(title) may contain content that is not suitable for all ages. Are you sure you want to view this souvenir?", bundle: #bundle)
    }
}

private struct MatureCover: ViewModifier {
    let active: Bool
    let radius: CGFloat
    let dim: Double

    func body(content: Content) -> some View {
        content
            .blur(radius: active ? radius : 0, opaque: true)
            .overlay { if active { Color.black.opacity(dim).allowsHitTesting(false) } }
    }
}

#Preview("Mature cover") {
    @Previewable @State var revealed = false
    let blocked = isMatureContentBlocked(adultOnly: true, preferences: DisplayPreferences(), revealed: revealed)
    RemoteImage(FakeData.hades.heroUrl, placeholderColor: HydraColors.surfaceHigh)
        .frame(height: 200)
        .clipShape(.rect(cornerRadius: HydraRadius.card))
        .matureCover(blocked, radius: 20, dim: 0.3)
        .matureGameDialog(isPresented: blocked, gameTitle: FakeData.hades.title) {
            revealed = true
        } onGoBack: {}
        .hydraUIPreview()
}
