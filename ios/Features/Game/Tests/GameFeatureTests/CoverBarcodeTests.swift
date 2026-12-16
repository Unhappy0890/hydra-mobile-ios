import Testing
@testable import GameFeature

@Suite struct CoverBarcodeTests {
    @Test func checkDigitMatchesKnownCodes() {
        // 4006381333931 is the textbook EAN-13.
        #expect(CoverBarcode.checkDigit("400638133393") == 1)
        #expect(CoverBarcode.checkDigit("200000000000") == 8)
    }

    @Test func digitsStartWithTheInStorePrefixAndCarryTheCheckDigit() {
        #expect(CoverBarcode.digits(objectId: "22376") == "2000000223766")
    }

    @Test func longIdsKeepTheirLastElevenDigits() {
        #expect(CoverBarcode.digits(objectId: "12345678901234").prefix(12) == "245678901234")
    }

    @Test func idsWithoutDigitsStillGiveThirteenDigits() {
        let digits = CoverBarcode.digits(objectId: "abc")
        #expect(digits.count == 13)
        #expect(digits.allSatisfy { $0.isNumber })
    }

    @Test func modulesHaveGuardsAndTheRightWidth() {
        let bits = String(CoverBarcode.modules("4006381333931").map { $0 ? "1" : "0" })
        #expect(bits.count == 95)
        #expect(bits.hasPrefix("101"))
        #expect(bits.hasSuffix("101"))
        #expect(Array(bits)[45..<50].map(String.init).joined() == "01010")
        // First digit 4 → parity LGLLGG; the second digit (0) is encoded with L.
        #expect(Array(bits)[3..<10].map(String.init).joined() == "0001101")
    }
}
