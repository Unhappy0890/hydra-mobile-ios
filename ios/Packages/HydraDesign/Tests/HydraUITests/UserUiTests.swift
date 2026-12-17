import Foundation
import Testing
import HydraModel
import HydraDesign
import SwiftUI
@testable import HydraUI

@Suite struct UserUiTests {
    private func user(_ id: String, avatar: String? = nil) -> UserSummary {
        UserSummary(id: id, displayName: "Someone", avatarUrl: avatar, isCloudSubscriber: false)
    }

    /// Indices from Kotlin's `(id.hashCode() and Int.MAX_VALUE) % 12`.
    @Test func paletteSlotsMatchJava() {
        #expect(avatarPaletteIndex("hello") == 99_162_322 % 12)
        #expect(avatarPaletteIndex("polygenelubricants") == 0, "Int.MIN_VALUE masks to 0")
        #expect(avatarPaletteIndex("") == 0)
        // "u-ana".hashCode() = 109_489_276 → 4
        #expect(JavaFormat.hashCode("u-ana") == 109_489_276)
        #expect(avatarPaletteIndex("u-ana") == 4)
    }

    @Test func meIsBrandBlue() {
        #expect(avatarColor(user("me")) == Color(hex: 0x3E62C0))
        #expect(avatarColor(user("u-ana")) == avatarPalette[4])
    }

    @Test func setAvatarsWin() {
        #expect(user("u-1", avatar: "https://cdn/a.png").avatarImageUrl() == "https://cdn/a.png")
    }

    @Test func generatedAvatarsAreSeededByTheEncodedId() {
        #expect(user("u-1").avatarImageUrl() == "https://hydra-api-us-east-1.losbroxas.org/avatars?seed=u-1")
        #expect(user("a b/c?é").avatarImageUrl(apiURL: URL(string: "https://api.example")!) == "https://api.example/avatars?seed=a%20b%2Fc%3F%C3%A9")
        #expect(androidUriEncode("_-!.~'()*") == "_-!.~'()*")
    }

    @Test func presenceDrivesTheOrb() {
        #expect(presenceOrb(nil) == nil)
        #expect(presenceOrb(.unknown) == nil)
        #expect(presenceOrb(.offline) == false)
        #expect(presenceOrb(.online) == true)
        #expect(presenceOrb(.inGame) == true)
    }

    @Test func sharedTransitionIds() {
        #expect(SharedTransitionID.avatar("u-1") == "avatar-u-1")
        #expect(SharedTransitionID.searchHeader == "search-header")
    }
}
