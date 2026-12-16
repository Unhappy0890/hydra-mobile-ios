import Foundation

extension HydraAPI {
    /// Every shop a library lists, as the desktop's profile asks for "All".
    public static let defaultShops = ["steam", "epic", "launchbox"]

    /// `POST /profile/games` for a game not played yet. `HydraJSON` leaves nils out of structs,
    /// but the API requires both keys, so the body is built by hand with an explicit `null`.
    public static func addGameBody(shop: String, objectId: String) -> JSONObject {
        [
            "objectId": .string(objectId),
            "shop": .string(shop),
            "playTimeInMilliseconds": .int(0),
            "lastTimePlayed": .null,
        ]
    }
}

extension String {
    /// Percent-encodes one path segment like Retrofit's `@Path`: a `/` or space in an id can't leak into the URL.
    public var pathSegment: String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove("/")
        return addingPercentEncoding(withAllowedCharacters: allowed) ?? self
    }
}
