import Foundation

/// The device's language, as Android's `Locale.getDefault()` reports it. `Locale.current` follows
/// the app's own localizations (English only), so this reads the person's preferred language.
public enum DeviceLocale {
    public static var current: Locale {
        Locale(identifier: Locale.preferredLanguages.first ?? "en")
    }

    /// The bare language code (`pt`, `en`), the way the hosted pages take it in `lng`; `en` when unknown.
    public static var languageCode: String {
        let code = current.language.languageCode?.identifier ?? ""
        return code.isEmpty ? "en" : code
    }
}
