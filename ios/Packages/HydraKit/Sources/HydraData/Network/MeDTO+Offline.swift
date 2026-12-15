import Foundation
import HydraNetwork

// `OfflineStore` saves wire models as JSON, but the account DTOs are `Decodable` only.
// These conformances write the same keys the decoder reads. TODO(shared): once `MeDTO`,
// `SubscriptionDTO` and `PlanDTO` are declared `Codable` in AccountDTOs.swift, delete this file.

extension MeDTO: Encodable {
    private enum Keys: String, CodingKey {
        case id, username, email, displayName, profileImageUrl, backgroundImageUrl, bio, profileVisibility
        case language, subscription, souvenirsVisibility, screenshotsVisibility, screenshotCommentsPolicy, allowCloudGifts
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encode(id, forKey: .id)
        try container.encodeIfPresent(username, forKey: .username)
        try container.encodeIfPresent(email, forKey: .email)
        try container.encode(displayName, forKey: .displayName)
        try container.encodeIfPresent(profileImageUrl, forKey: .profileImageUrl)
        try container.encodeIfPresent(backgroundImageUrl, forKey: .backgroundImageUrl)
        try container.encodeIfPresent(bio, forKey: .bio)
        try container.encodeIfPresent(profileVisibility, forKey: .profileVisibility)
        try container.encodeIfPresent(language, forKey: .language)
        try container.encodeIfPresent(subscription, forKey: .subscription)
        try container.encodeIfPresent(souvenirsVisibility, forKey: .souvenirsVisibility)
        try container.encodeIfPresent(screenshotsVisibility, forKey: .screenshotsVisibility)
        try container.encodeIfPresent(screenshotCommentsPolicy, forKey: .screenshotCommentsPolicy)
        try container.encodeIfPresent(allowCloudGifts, forKey: .allowCloudGifts)
    }

    /// Kotlin's `copy(language = …)`.
    func with(language: String?) -> MeDTO {
        MeDTO(
            id: id, username: username, email: email, displayName: displayName,
            profileImageUrl: profileImageUrl, backgroundImageUrl: backgroundImageUrl, bio: bio,
            profileVisibility: profileVisibility, language: language, subscription: subscription,
            souvenirsVisibility: souvenirsVisibility, screenshotsVisibility: screenshotsVisibility,
            screenshotCommentsPolicy: screenshotCommentsPolicy, allowCloudGifts: allowCloudGifts
        )
    }
}

extension SubscriptionDTO: Encodable {
    private enum Keys: String, CodingKey { case status, expiresAt, plan }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encodeIfPresent(status, forKey: .status)
        try container.encodeIfPresent(expiresAt, forKey: .expiresAt)
        try container.encodeIfPresent(plan, forKey: .plan)
    }
}

extension PlanDTO: Encodable {
    private enum Keys: String, CodingKey { case type }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: Keys.self)
        try container.encodeIfPresent(type, forKey: .type)
    }
}
