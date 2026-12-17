import Foundation

/// The barcode on the back of a classic's cover, Android's `CoverBarcode.kt`.
enum CoverBarcode {
    /// The 13 digits printed under the barcode. They're made from the game's LaunchBox id and start
    /// with 2, the EAN prefix for in-store numbers, so they never spell a real product's code. The
    /// last digit is the EAN-13 check digit.
    static func digits(objectId: String) -> String {
        var idDigits = objectId.filter(\.isASCIIDigit)
        if idDigits.isEmpty { idDigits = String(UInt32(bitPattern: javaHashCode(objectId))) }
        let kept = String(idDigits.suffix(11))
        let body = "2" + String(repeating: "0", count: 11 - kept.count) + kept
        return body + String(checkDigit(body))
    }

    static func checkDigit(_ first12: String) -> Int {
        precondition(first12.count == 12 && first12.allSatisfy(\.isASCIIDigit), "EAN-13 needs 12 digits, got \"\(first12)\"")
        let sum = first12.enumerated().reduce(0) { total, item in
            total + Int(String(item.element))! * (item.offset % 2 == 0 ? 1 : 3)
        }
        return (10 - sum % 10) % 10
    }

    /// The 95 modules (true = bar) of an EAN-13 barcode for `digits`, guards included.
    static func modules(_ digits: String) -> [Bool] {
        precondition(digits.count == 13 && digits.allSatisfy(\.isASCIIDigit), "EAN-13 needs 13 digits, got \"\(digits)\"")
        let values = digits.map { Int(String($0))! }
        let parity = Array(parities[values[0]])
        var pattern = "101"
        for i in 1...6 { pattern += parity[i - 1] == "L" ? left[values[i]] : even[values[i]] }
        pattern += "01010"
        for i in 7...12 { pattern += right[values[i]] }
        pattern += "101"
        return pattern.map { $0 == "1" }
    }

    /// Kotlin's `String.hashCode()`, so an id without digits gets Android's numbers.
    private static func javaHashCode(_ string: String) -> Int32 {
        string.utf16.reduce(Int32(0)) { hash, unit in hash &* 31 &+ Int32(unit) }
    }

    private static let left = ["0001101", "0011001", "0010011", "0111101", "0100011", "0110001", "0101111", "0111011", "0110111", "0001011"]
    private static let even = ["0100111", "0110011", "0011011", "0100001", "0011101", "0111001", "0000101", "0010001", "0001001", "0010111"]
    private static let right = ["1110010", "1100110", "1101100", "1000010", "1011100", "1001110", "1010000", "1000100", "1001000", "1110100"]
    private static let parities = ["LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG", "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL"]
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
