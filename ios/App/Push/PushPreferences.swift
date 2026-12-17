import Foundation
import HydraData

/// What push remembers between launches. Android's `PushPreferences` (the `hydra_push` file).
final class PushPreferences {
    private static let keyRegistered = "hydra_push.registered"
    private static let keyPermissionAsked = "hydra_push.permission_asked"

    private let store: any KeyValueStore

    init(store: any KeyValueStore) {
        self.store = store
    }

    /// This device asked APNs for a token since it last unregistered.
    var registered: Bool {
        get { store.bool(forKey: Self.keyRegistered) ?? false }
        set { store.set(newValue, forKey: Self.keyRegistered) }
    }

    /// The notification permission was asked for once already; it's never asked again.
    var permissionAsked: Bool {
        get { store.bool(forKey: Self.keyPermissionAsked) ?? false }
        set { store.set(newValue, forKey: Self.keyPermissionAsked) }
    }
}
