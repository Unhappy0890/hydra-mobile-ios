import Foundation
import Security

/// One generic-password Keychain item, readable after the first unlock so the session can
/// refresh in the background, and never migrated to another device (Android's Keystore key
/// isn't backed up either). Kept tiny: the logic around it is tested through `SecureItemStorage`.
public struct KeychainItem: SecureItemStorage {
    public struct Failure: Error, Equatable {
        public let status: OSStatus
    }

    public let service: String
    public let account: String

    public init(service: String = "gg.hydralauncher.mobile", account: String = "session") {
        self.service = service
        self.account = account
    }

    public func load() throws -> Data? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess: return (result as? Data) ?? Data()
        case errSecItemNotFound: return nil
        default: throw Failure(status: status)
        }
    }

    public func save(_ data: Data) throws {
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw Failure(status: status) }
        let added = SecItemAdd(baseQuery.merging(attributes) { $1 } as CFDictionary, nil)
        guard added == errSecSuccess else { throw Failure(status: added) }
    }

    public func delete() throws {
        let status = SecItemDelete(baseQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecUseDataProtectionKeychain as String: true,
        ]
    }
}
