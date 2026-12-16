import Foundation

/// JSON coding shared by every API call. Mirrors Android's lenient `HydraJson`:
/// - unknown keys are ignored (JSONDecoder's default);
/// - optional properties decode missing keys and `null` alike as nil (synthesized `Codable`);
/// - optionals are omitted when encoding (synthesized `encodeIfPresent`).
///
/// Swift has no `coerceInputValues`: a DTO field the API may send as `null` or leave out must be
/// optional, and the mapper applies the default. Dates stay `String` in DTOs and are parsed by
/// mappers with `HydraDates`.
public enum HydraJSON {
    public static func decoder() -> JSONDecoder {
        JSONDecoder()
    }

    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }
}

/// ISO-8601 parsing for the API's timestamps, with and without fractional seconds.
public enum HydraDates {
    public static func parse(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: string) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: string)
    }
}
