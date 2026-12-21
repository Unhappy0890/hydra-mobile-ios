import Foundation
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Section titles and icons live here; the enum itself is in HydraUI (Android's
/// `SettingsSection(titleRes, icon, needsAccount)`).
extension SettingsSection {
    var title: String {
        switch self {
        case .account: String(localized: "Account", bundle: #bundle)
        case .privacy: String(localized: "Privacy", bundle: #bundle)
        case .content: String(localized: "Content", bundle: #bundle)
        case .classics: String(localized: "Hydra Classics", bundle: #bundle)
        case .app: String(localized: "App", bundle: #bundle)
        }
    }

    var icon: HydraIcon {
        switch self {
        case .account: .user
        case .privacy: .lock
        case .content: .eye
        case .classics: .gamepad
        case .app: .info
        }
    }
}

extension CommentsPolicy {
    var label: String {
        switch self {
        case .everyone: String(localized: "Everyone", bundle: #bundle)
        case .friends: String(localized: "Friends only", bundle: #bundle)
        case .nobody: String(localized: "Nobody", bundle: #bundle)
        }
    }
}

extension TrailerAutoplay {
    var label: String {
        switch self {
        case .off: String(localized: "Off", bundle: #bundle)
        case .wifiOnly: String(localized: "On Wi-Fi only", bundle: #bundle)
        case .always: String(localized: "Always", bundle: #bundle)
        }
    }
}

extension AccountPage {
    var title: String {
        switch self {
        case .email: String(localized: "Update email", bundle: #bundle)
        case .password: String(localized: "Update password", bundle: #bundle)
        case .delete: String(localized: "Delete account", bundle: #bundle)
        }
    }
}

/// The Hydra Cloud card's second line.
enum CloudSummary {
    static func subtitle(_ cloud: CloudSubscription?, formatDate: (Date) -> String = mediumDate) -> String {
        guard let cloud else { return String(localized: "Not subscribed", bundle: #bundle) }
        let date = formatDate(Date(timeIntervalSince1970: TimeInterval(cloud.expiresAt) / 1000))
        if cloud.renewing { return String(localized: "Renews on \(date)", bundle: #bundle) }
        if cloud.active { return String(localized: "Active until \(date)", bundle: #bundle) }
        return String(localized: "Expired on \(date)", bundle: #bundle)
    }

    static func mediumDate(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(DeviceLocale.current))
    }
}

func appLanguageName(preferences: [String] = Locale.preferredLanguages, localizations: [String] = Bundle.main.localizations) -> String {
    let localization = Bundle.preferredLocalizations(from: localizations, forPreferences: preferences).first ?? "en"
    let locale = Locale(identifier: localization)
    let name = locale.localizedString(forIdentifier: localization) ?? localization
    return name.prefix(1).uppercased(with: locale) + name.dropFirst()
}
