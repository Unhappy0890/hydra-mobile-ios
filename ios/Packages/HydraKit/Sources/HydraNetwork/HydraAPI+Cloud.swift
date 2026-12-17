import Foundation

// Cloud endpoints of Android's `HydraApi`.

extension HydraAPI {
    public func cloudSavesUsage() async throws -> CloudSavesUsageDTO {
        try await client.decode(HTTPRequest(.get, "profile/usage/cloud-saves"))
    }

    public func subscriptionUsage() async throws -> SubscriptionUsageDTO {
        try await client.decode(HTTPRequest(.get, "profile/usage"))
    }

    public func cloudSnapshots(
        shop: String,
        objectId: String,
        recompilationSlug: String? = nil
    ) async throws -> [CloudSnapshotDTO] {
        try await client.decode(
            HTTPRequest(.get, "profile/cloud-saves/snapshots",
                query: .query(.q("shop", shop), .q("objectId", objectId), .q("recompilationSlug", recompilationSlug))
            )
        )
    }

    public func deleteCloudSnapshots(shop: String, objectId: String, recompilationSlug: String? = nil) async throws {
        try await client.send(
            HTTPRequest(.delete, "profile/cloud-saves/snapshots",
                query: .query(.q("shop", shop), .q("objectId", objectId), .q("recompilationSlug", recompilationSlug))
            )
        )
    }

    public func gameArtifacts(shop: String, objectId: String) async throws -> [GameArtifactDTO] {
        try await client.decode(
            HTTPRequest(.get, "profile/games/artifacts",
                query: .query(.q("shop", shop), .q("objectId", objectId))
            )
        )
    }

    public func renameGameArtifact(id: String, request: GameArtifactLabelDTO) async throws {
        try await client.send(HTTPRequest.json(.put, "profile/games/artifacts/\(id.pathSegment)", body: request))
    }

    public func freezeGameArtifact(id: String) async throws {
        try await client.send(HTTPRequest(.put, "profile/games/artifacts/\(id.pathSegment)/freeze"))
    }

    public func unfreezeGameArtifact(id: String) async throws {
        try await client.send(HTTPRequest(.put, "profile/games/artifacts/\(id.pathSegment)/unfreeze"))
    }

    public func deleteGameArtifact(id: String) async throws {
        try await client.send(HTTPRequest(.delete, "profile/games/artifacts/\(id.pathSegment)"))
    }

    public func snapshotManifest(snapshotId: String) async throws -> SnapshotManifestDTO {
        try await client.decode(
            HTTPRequest(.get, "profile/cloud-saves/snapshot-restore-manifest",
                query: .query(.q("snapshotId", snapshotId))
            )
        )
    }

    public func emulationSaves(shop: String, objectId: String) async throws -> [EmulationSaveDTO] {
        try await client.decode(
            HTTPRequest(.get, "profile/emulation-saves",
                query: .query(.q("shop", shop), .q("objectId", objectId))
            )
        )
    }

    public func renameEmulationSave(id: String, request: EmulationSaveLabelDTO) async throws {
        try await client.send(HTTPRequest.json(.put, "profile/emulation-saves/\(id.pathSegment)", body: request))
    }

    public func deleteEmulationSave(id: String) async throws {
        try await client.send(HTTPRequest(.delete, "profile/emulation-saves/\(id.pathSegment)"))
    }

    public func cloudGift(id: String) async throws -> CloudGiftDTO {
        try await client.decode(HTTPRequest(.get, "cloud-gifts/\(id.pathSegment)"))
    }

    public func acceptCloudGift(id: String) async throws {
        try await client.send(HTTPRequest(.post, "cloud-gifts/\(id.pathSegment)/accept"))
    }
}
