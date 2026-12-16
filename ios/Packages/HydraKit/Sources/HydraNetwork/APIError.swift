import Foundation

/// Every failure the network layer throws, besides `CancellationError`, which always passes
/// through untouched so cancelled tasks stay cancelled.
public enum APIError: Error, Sendable, Equatable {
    /// The server answered outside 2xx. `headers` are the response's, for the ones callers act on
    /// (`Retry-After`); look them up case-insensitively with `header(_:)`.
    case http(status: Int, body: Data, headers: [String: String] = [:])
    /// No connection (offline, lost connection, host unreachable, timed out).
    case offline
    /// Any other transport failure.
    case transport(code: Int)
    /// The response didn't decode into the expected DTO.
    case decoding(String)
    /// The request couldn't be built (bad path or base URL).
    case invalidRequest(String)

    public var status: Int? {
        if case let .http(status, _, _) = self { status } else { nil }
    }

    public var isNotFound: Bool { status == 404 }
    public var isUnauthorized: Bool { status == 401 }
    public var isOffline: Bool { self == .offline }

    /// A response header of an `http` error, by case-insensitive name.
    public func header(_ name: String) -> String? {
        guard case let .http(_, _, headers) = self else { return nil }
        return headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    /// The `Retry-After` header of an `http` error, read as Android does (`trim().toLongOrNull()`):
    /// whole seconds. An HTTP-date, or any other text, is nil. Callers clamp it to what they allow.
    public var retryAfter: Duration? {
        guard let value = header("Retry-After"),
              let seconds = Int64(value.trimmingCharacters(in: .whitespacesAndNewlines))
        else { return nil }
        return .seconds(seconds)
    }

    /// The error body's `message` field when the API sent one, else nil.
    public var serverMessage: String? {
        guard case let .http(_, body, _) = self,
              let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else { return nil }
        return object["message"] as? String
    }
}

extension URLError {
    var isConnectivityFailure: Bool {
        switch code {
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost,
             .timedOut, .dataNotAllowed, .internationalRoamingOff, .dnsLookupFailed:
            true
        default:
            false
        }
    }
}
