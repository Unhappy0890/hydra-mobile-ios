import Foundation
import HydraDesign
import HydraModel
import HydraUI

/// Section titles and icons live here; the enum itself is in HydraUI (Android's
/// `SettingsSection(titleRes, icon, needsAccount)`).
extension SettingsSection {
    var title: String {
        switch self {
        case .account: "Account"
        case .privacy: "Privacy"
        case .content: "Content"
        case .classics: "Hydra Classics"
        case .app: "App"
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
        case .everyone: "Everyone"
        case .friends: "Friends only"
        case .nobody: "Nobody"
        }
    }
}

extension TrailerAutoplay {
    var label: String {
        switch self {
        case .off: "Off"
        case .wifiOnly: "On Wi-Fi only"
        case .always: "Always"
        }
    }
}

extension AccountPage {
    var title: String {
        switch self {
        case .email: "Update email"
        case .password: "Update password"
        case .delete: "Delete account"
        }
    }
}

/// The Hydra Cloud card's second line.
enum CloudSummary {
    static func subtitle(_ cloud: CloudSubscription?, formatDate: (Date) -> String = mediumDate) -> String {
        guard let cloud else { return "Not subscribed" }
        let date = formatDate(Date(timeIntervalSince1970: TimeInterval(cloud.expiresAt) / 1000))
        if cloud.renewing { return "Renews on \(date)" }
        if cloud.active { return "Active until \(date)" }
        return "Expired on \(date)"
    }

    static func mediumDate(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }
}

func appLanguageName(_ localization: String) -> String {
    let locale = Locale(identifier: localization)
    let name = locale.localizedString(forIdentifier: localization) ?? localization
    return name.prefix(1).uppercased(with: locale) + name.dropFirst()
}
