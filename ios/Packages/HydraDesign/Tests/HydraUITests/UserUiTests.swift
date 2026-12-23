import Foundation
import Testing
import HydraModel
import HydraDesign
import HydraShared
import SwiftUI
@testable import HydraUI

@Suite struct UserUiTests {
    private func user(_ id: String, avatar: String? = nil) -> UserSummary {
        UserSummary(id: id, displayName: "Someone", avatarUrl: avatar, isCloudSubscriber: false)
    }

    @Test func meIsBrandBlue() {
        #expect(avatarColor(user("me")) == HydraColors.brandBlue)
        #expect(avatarColor(user("u-ana")) == Color(hex: 0x94A3B8))
    }

    @Test func setAvatarsWin() {
        #expect(user("u-1", avatar: "https://cdn/a.png").avatarImageUrl() == "https://cdn/a.png")
    }

    @Test func generatedAvatarsAreSeededByTheEncodedId() {
        #expect(user("u-1").avatarImageUrl() == "https://hydra-api-us-east-1.losbroxas.org/avatars?seed=u-1")
        #expect(user("a b/c?é").avatarImageUrl(apiURL: URL(string: "https://api.example")!) == "https://api.example/avatars?seed=a%20b%2Fc%3F%C3%A9")
    }

    @Test func avatarTextColorsAreTheThemeOnes() {
        #expect(Color(hex: AvatarRules.darkText) == HydraColors.background)
        #expect(ColorMath.content(on: Color(hex: 0xFACC15)) == HydraColors.background)
        #expect(ColorMath.content(on: HydraColors.brandBlue) == .white)
    }

    @Test func presenceDrivesTheOrb() {
        #expect(presenceOrb(nil) == nil)
        #expect(presenceOrb(.unknown) == nil)
        #expect(presenceOrb(.offline) == false)
        #expect(presenceOrb(.online) == true)
        #expect(presenceOrb(.inGame) == true)
    }
}
