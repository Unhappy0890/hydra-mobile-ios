import Foundation

public struct RegisterPushTokenRequestDTO: Codable, Sendable {
    public let installationId: String
    public let platform: String
    public let language: String

    public init(installationId: String, platform: String, language: String) {
        self.installationId = installationId
        self.platform = platform
        self.language = language
    }
}
