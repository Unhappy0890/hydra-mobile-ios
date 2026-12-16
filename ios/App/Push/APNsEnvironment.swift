import Foundation
import HydraData

extension NetworkPushRepository.APNsEnvironment {
    /// Which APNs host this build's tokens belong to: the signed `aps-environment`. Xcode builds
    /// and ad hoc builds carry their provisioning profile, which says; App Store and TestFlight
    /// builds carry none and are always production. The simulator talks to the sandbox.
    static var current: Self {
        #if targetEnvironment(simulator)
        return .development
        #else
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let profile = try? Data(contentsOf: url) else { return .production }
        return environment(inProvisioningProfile: profile) ?? .production
        #endif
    }

    /// The profile is a signed envelope around a plist; the plist is read where it sits.
    static func environment(inProvisioningProfile profile: Data) -> Self? {
        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex) else { return nil }
        let plist = profile[start.lowerBound..<end.upperBound]
        guard let root = try? PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any],
              let entitlements = root["Entitlements"] as? [String: Any],
              let value = entitlements["aps-environment"] as? String else { return nil }
        return Self(rawValue: value)
    }
}
