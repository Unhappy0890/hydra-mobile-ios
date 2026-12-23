import SwiftUI
import Testing
import UIKit
@testable import HydraDesign

@Suite struct HydraIconTests {
    @Test func everyIconIsASymbolOrAGlyph() {
        for icon in HydraIcon.allCases {
            #expect((icon.systemName == nil) != (icon.glyph == nil), "\(icon)")
        }
    }

    @Test func everySymbolExists() {
        for icon in HydraIcon.allCases {
            guard let name = icon.systemName else { continue }
            #expect(UIImage(systemName: name) != nil, "\(icon) → \(name)")
        }
    }

    @Test func customGlyphsAreTheOnesSFSymbolsLacks() {
        let custom = HydraIcon.allCases.filter { $0.systemName == nil }
        #expect(Set(custom) == [.hydraLogo, .steamLibrary, .epicLibrary, .epicLogo, .cloudOff])
    }

    @Test func customGlyphsParse() throws {
        for icon in HydraIcon.allCases {
            switch icon.glyph {
            case let .filled(data, _)?, let .stroked(data)?:
                #expect(try !SVGPath.commands(data).isEmpty, "\(icon)")
            case nil:
                continue
            }
        }
    }

    @Test func keepsEveryAndroidIcon() {
        let androidIconCount = 94
        let iconsDrawnAsShapes = ["HydraCreature"]
        #expect(HydraIcon.allCases.count == androidIconCount - iconsDrawnAsShapes.count)
    }

    /// A font around the icon sizes its symbol; with none, `size` does (20 ≈ a 17 pt body symbol).
    @Test func symbolsFollowTheFontAroundThemElseTheirSize() {
        #expect(HydraIconImage.symbolFont(around: .caption2, glyphSize: 20) == .caption2)
        #expect(HydraIconImage.symbolFont(around: nil, glyphSize: 20) == .system(size: 17))
        #expect(HydraIconImage.symbolFont(around: nil, glyphSize: 40) == .system(size: 34))
    }

    /// The List-row bug: with no font set, the symbol now grows with `.dynamicTypeSize` itself.
    @MainActor @Test func symbolsScaleWithDynamicTypeOnTheirOwn() throws {
        func width(_ size: DynamicTypeSize, _ icon: HydraIcon) throws -> Int {
            let renderer = ImageRenderer(content: HydraIconImage(icon).dynamicTypeSize(size))
            renderer.scale = 1
            return try #require(renderer.cgImage).width
        }
        for icon in [HydraIcon.user, .lock, .hydraLogo] {
            let standard = try width(.large, icon)
            #expect(try width(.accessibility3, icon) > standard * 3 / 2, "\(icon)")
            #expect(try width(.xSmall, icon) < standard, "\(icon)")
        }
    }
}
