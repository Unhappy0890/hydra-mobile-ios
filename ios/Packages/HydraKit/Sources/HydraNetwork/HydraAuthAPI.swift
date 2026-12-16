import Foundation

/// Session token endpoints, same contract as the desktop launcher. Android's `HydraAuthApi`.
///
/// Build it on an `HTTPClient` created **without** a token provider: the session manager calls it
/// from inside a refresh, so it must never sign its own requests or refresh on a 401.
public struct HydraAuthAPI: Sendable {
    public let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }

    /// `POST auth/refresh`. Nil when the server answers 2xx with no body.
    public func refresh(request: RefreshTokenRequestDTO) async throws -> RefreshTokenResponseDTO? {
        try await client.decodeIfPresent(HTTPRequest.json(.post, "auth/refresh", body: request))
    }

    /// `POST auth/logout`: ends the server session. `authorization` is `Bearer <access token>`;
    /// an expired one is accepted.
    public func logout(authorization: String) async throws {
        try await client.send(HTTPRequest(.post, "auth/logout", headers: ["Authorization": authorization]))
    }
}
