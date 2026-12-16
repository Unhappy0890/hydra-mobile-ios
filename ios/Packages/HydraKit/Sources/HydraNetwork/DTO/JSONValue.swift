import Foundation

/// Kotlin's `JsonElement`: any JSON value, for payloads whose shape depends on context
/// (realtime events, notification variables) or that the app only passes through.
public enum JSONValue: Codable, Sendable, Hashable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int64.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case let .bool(value): try container.encode(value)
        case let .int(value): try container.encode(value)
        case let .double(value): try container.encode(value)
        case let .string(value): try container.encode(value)
        case let .array(value): try container.encode(value)
        case let .object(value): try container.encode(value)
        }
    }

    /// Kotlin's `decodeFromJsonElement`: this value read as a `T`.
    public func decoded<T: Decodable>(_ type: T.Type = T.self) throws -> T {
        try HydraJSON.decoder().decode(T.self, from: HydraJSON.encoder().encode(self))
    }

    /// Kotlin's `JsonPrimitive.content`: the text of a string, number or boolean; nil for null and containers.
    public var content: String? {
        switch self {
        case let .string(value): value
        case let .int(value): String(value)
        case let .double(value): String(value)
        case let .bool(value): String(value)
        case .null, .array, .object: nil
        }
    }

    public var stringValue: String? {
        if case let .string(value) = self { value } else { nil }
    }

    public var objectValue: JSONObject? {
        if case let .object(value) = self { value } else { nil }
    }

    public var arrayValue: [JSONValue]? {
        if case let .array(value) = self { value } else { nil }
    }
}

/// Kotlin's `JsonObject`.
public typealias JSONObject = [String: JSONValue]
