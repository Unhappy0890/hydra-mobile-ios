import Foundation
import HydraNetwork

extension MeDTO {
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
