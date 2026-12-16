import Foundation

public struct RegisterPushTokenRequestDTO: Codable, Sendable {
    public let installationId: String
    public let platform: String
    public let language: String
    /// iOS only: the APNs device token (lowercase hex). Android's installation ID is itself the address.
    public let token: String?
    /// iOS only: `development` or `production`, so the server picks the APNs host.
    public let apnsEnvironment: String?

    public init(installationId: String, platform: String, language: String, token: String? = nil, apnsEnvironment: String? = nil) {
        self.installationId = installationId
        self.platform = platform
        self.language = language
        self.token = token
        self.apnsEnvironment = apnsEnvironment
    }
}
