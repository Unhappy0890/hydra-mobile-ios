import HydraData
import HydraModel
import OSLog
import UIKit

@MainActor
enum LauncherIcon {
    private static let logger = Logger(subsystem: "gg.hydralauncher.mobile", category: "LauncherIcon")

    static func alternateIconName(_ icon: AppIcon) -> String? {
        icon == .default ? nil : "AppIcon-\(icon.rawValue)"
    }

    static func apply(_ icon: AppIcon, preferences: any DisplayPreferencesRepository) async {
        let application = UIApplication.shared
        let name = alternateIconName(icon)
        guard application.supportsAlternateIcons, application.alternateIconName != name else { return }
        do {
            try await application.setAlternateIconName(name)
        } catch {
            logger.error("App icon \(icon.rawValue, privacy: .public) wasn't applied: \(error.localizedDescription, privacy: .public)")
            let applied = AppIcon.allCases.first { alternateIconName($0) == application.alternateIconName } ?? .default
            if preferences.currentPreferences.appIcon == icon { preferences.setAppIcon(applied) }
        }
    }
}
