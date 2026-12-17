import Foundation
import HydraNetwork

/// Decodes a DTO from JSON the way the API client does: `try dto("{...}")` with the type inferred,
/// or `try dto(FooDTO.self, "{...}")`.
func dto<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try HydraJSON.decoder().decode(T.self, from: Data(json.utf8))
}

func dto<T: Decodable>(_ json: String) throws -> T {
    try dto(T.self, json)
}

let enUS = Locale(identifier: "en_US")
