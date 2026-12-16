import Foundation
import HydraData

/// Android's `LegalLinks`: Hydra's privacy policy and terms of use, in Brazilian Portuguese when
/// the device's language is Portuguese. URLs rather than strings, ready for `Link` and `openURL`.
public enum LegalLinks {
    private static let base = "https://legal.hydralauncher.gg"
    private static let portuguese = "pt"
    private static let portuguesePath = "/pt-BR"

    public static func privacyPolicy(locale: Locale = DeviceLocale.current) -> URL {
        page("privacy-policy.html", locale: locale)
    }

    public static func termsOfUse(locale: Locale = DeviceLocale.current) -> URL {
        page("terms-of-use.html", locale: locale)
    }

    private static func page(_ name: String, locale: Locale) -> URL {
        let prefix = locale.language.languageCode?.identifier == portuguese ? portuguesePath : ""
        return URL(string: "\(base)\(prefix)/\(name)")!
    }
}
