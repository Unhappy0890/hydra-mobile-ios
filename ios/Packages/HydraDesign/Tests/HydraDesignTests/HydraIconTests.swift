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
        // HydraIcons.kt declares 91 icons (+ LOGO_PATH).
        #expect(HydraIcon.allCases.count == 91)
    }
}
