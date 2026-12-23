import Foundation
import Testing
@testable import HydraShared

@Suite struct AvatarRulesTests {
    @Test func hashCodesMatchJava() {
        #expect(AvatarRules.javaHashCode("") == 0)
        #expect(AvatarRules.javaHashCode("hello") == 99_162_322)
        #expect(AvatarRules.javaHashCode("u-ana") == 109_489_276)
        #expect(AvatarRules.javaHashCode("Aa") == AvatarRules.javaHashCode("BB"))
        #expect(AvatarRules.javaHashCode("polygenelubricants") == Int32.min)
    }

    @Test func paletteSlotsMatchJava() {
        #expect(AvatarRules.paletteIndex(userId: "hello") == 99_162_322 % 12)
        #expect(AvatarRules.paletteIndex(userId: "polygenelubricants") == 0)
        #expect(AvatarRules.paletteIndex(userId: "") == 0)
        #expect(AvatarRules.paletteIndex(userId: "u-ana") == 4)
    }

    @Test func colorsComeFromThePaletteExceptMe() {
        #expect(AvatarRules.color(userId: "u-ana") == 0x94A3B8)
        #expect(AvatarRules.color(userId: "me") == 0x3E62C0)
    }

    @Test func textTurnsDarkOnBrightColors() {
        #expect(AvatarRules.textColor(on: 0xFACC15) == AvatarRules.darkText)
        #expect(AvatarRules.textColor(on: 0x2DD4BF) == AvatarRules.darkText)
        #expect(AvatarRules.textColor(on: 0xFB7185) == AvatarRules.lightText)
        #expect(AvatarRules.textColor(on: 0x3E62C0) == AvatarRules.lightText)
    }

    @Test func theOwnPictureWinsOverTheGeneratedOne() {
        let api = HydraEnvironment.staging.apiURL
        #expect(AvatarRules.imageUrl(userId: "u-1", avatarUrl: "https://cdn/a.png", apiURL: api) == "https://cdn/a.png")
        #expect(AvatarRules.imageUrl(userId: "u-1", avatarUrl: nil, apiURL: api) == "https://api-staging.hydralauncher.gg/avatars?seed=u-1")
        #expect(AvatarRules.imageUrl(userId: "a b/c?é", avatarUrl: nil, apiURL: URL(string: "https://api.example")!) == "https://api.example/avatars?seed=a%20b%2Fc%3F%C3%A9")
        #expect(AvatarRules.androidUriEncode("_-!.~'()*") == "_-!.~'()*")
    }

    @Test(arguments: [
        ("Nova", "N"), ("nova star", "NS"), ("Nova Star Light", "NS"), ("nova_star-light", "NS"), ("  nova  ", "N"),
        ("42 cats", "4C"), ("Жора Ёлкин", "ЖЁ"), ("ßeta", "SS"), ("!!!", "!"), (" ★ ", "★"), ("🐉", "🐉"),
        ("🐉 dragon", "D"), ("𝒜lpha", "𝒜"), ("e\u{301}a", "EA"), ("", "?"), ("   ", "?"),
    ])
    func initials(name: String, expected: String) {
        #expect(AvatarRules.initials(name) == expected)
    }
}
