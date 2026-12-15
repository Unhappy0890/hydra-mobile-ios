import Foundation

/// Every failure the network layer throws, besides `CancellationError`, which always passes
/// through untouched so cancelled tasks stay cancelled.
public enum APIError: Error, Sendable, Equatable {
    /// The server answered outside 2xx.
    case http(status: Int, body: Data)
    /// No connection (offline, lost connection, host unreachable, timed out).
    case offline
    /// Any other transport failure.
    case transport(code: Int)
    /// The response didn't decode into the expected DTO.
    case decoding(String)
    /// The request couldn't be built (bad path or base URL).
    case invalidRequest(String)

    public var status: Int? {
        if case let .http(status, _) = self { status } else { nil }
    }

    public var isNotFound: Bool { status == 404 }
    public var isUnauthorized: Bool { status == 401 }
    public var isOffline: Bool { self == .offline }

    /// The error body's `message` field when the API sent one, else nil.
    public var serverMessage: String? {
        guard case let .http(_, body) = self,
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
