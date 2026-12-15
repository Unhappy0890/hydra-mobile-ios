import Foundation

// Profile endpoints of Android's `HydraApi`.

extension HydraAPI {
    public func me() async throws -> MeDTO {
        try await client.decode(HTTPRequest(.get, "profile/me"))
    }

    public func updateProfile(request: UpdateProfileRequestDTO) async throws {
        try await client.send(HTTPRequest.json(.patch, "profile", body: request))
    }

    public func updateProfileFields(body: JSONObject) async throws {
        try await client.send(HTTPRequest.json(.patch, "profile", body: body))
    }

    public func profileImageUploadUrl(request: ImageUploadRequestDTO) async throws -> ProfileImageUploadDTO {
        try await client.decode(HTTPRequest.json(.post, "presigned-urls/profile-image", body: request))
    }

    public func backgroundImageUploadUrl(request: ImageUploadRequestDTO) async throws -> BackgroundImageUploadDTO {
        try await client.decode(HTTPRequest.json(.post, "presigned-urls/background-image", body: request))
    }

    public func setSouvenirVisibility(souvenirId: String, request: SouvenirVisibilityRequestDTO) async throws {
        try await client.send(
            HTTPRequest.json(.patch, "profile/souvenirs/\(souvenirId.pathSegment)/visibility", body: request)
        )
    }

    public func deleteSouvenir(souvenirId: String) async throws {
        try await client.send(HTTPRequest(.delete, "profile/souvenirs/\(souvenirId.pathSegment)"))
    }
}
