import Foundation

public enum AvatarRules {
    public static let palette: [UInt32] = [
        0xC084FC, 0x2DD4BF, 0xFB923C, 0x38BDF8, 0x94A3B8, 0xFB7185,
        0xA3E635, 0xFBBF24, 0xF472B6, 0x60A5FA, 0xA78BFA, 0xFACC15,
    ]
    public static let brandBlue: UInt32 = 0x3E62C0
    public static let darkText: UInt32 = 0x151515
    public static let lightText: UInt32 = 0xFFFFFF
    public static let darkTextLuminance = 0.4

    public static func paletteIndex(userId: String) -> Int {
        Int(javaHashCode(userId) & Int32.max) % palette.count
    }

    public static func color(userId: String) -> UInt32 {
        userId == "me" ? brandBlue : palette[paletteIndex(userId: userId)]
    }

    public static func textColor(on background: UInt32) -> UInt32 {
        let (red, green, blue) = components(background)
        return relativeLuminance(red: red, green: green, blue: blue) > darkTextLuminance ? darkText : lightText
    }

    public static func imageUrl(userId: String, avatarUrl: String?, apiURL: URL) -> String {
        if let avatarUrl { return avatarUrl }
        let base = apiURL.absoluteString.hasSuffix("/") ? apiURL.absoluteString : apiURL.absoluteString + "/"
        return "\(base)avatars?seed=\(androidUriEncode(userId))"
    }

    public static func initials(_ name: String) -> String {
        let words = name.unicodeScalars.split { !isLetterOrNumber($0) }
        let letters = words.prefix(2).compactMap(\.first).map(String.init).joined()
        let fallback = name.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.first.map(String.init) ?? "?"
        return (letters.isEmpty ? fallback : letters).uppercased()
    }

    public static func relativeLuminance(red: Double, green: Double, blue: Double) -> Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    static func components(_ hex: UInt32) -> (red: Double, green: Double, blue: Double) {
        (Double((hex >> 16) & 0xFF) / 255, Double((hex >> 8) & 0xFF) / 255, Double(hex & 0xFF) / 255)
    }

    static func javaHashCode(_ string: String) -> Int32 {
        string.utf16.reduce(Int32(0)) { hash, unit in hash &* 31 &+ Int32(unit) }
    }

    static func androidUriEncode(_ string: String) -> String {
        string.addingPercentEncoding(withAllowedCharacters: androidUriAllowed) ?? string
    }

    private static let androidUriAllowed = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-!.~'()*"
    )

    private static func isLetterOrNumber(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .decimalNumber, .letterNumber, .otherNumber: true
        default: false
        }
    }
}
