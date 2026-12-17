import Foundation
import HydraModel
import HydraNetwork
import Testing
@testable import HydraData

@Suite struct NetworkCloudRepositoryTests {
    private let fixture = MediaFixture()

    private func repository() -> NetworkCloudRepository {
        NetworkCloudRepository(api: fixture.server.api, account: fixture.account)
    }

    @Test func cloudActiveFollowsTheSubscription() async throws {
        let repository = repository()
        try await waitUntil { repository.currentCloudActive }
    }

    @Test func cloudGamesMergeSnapshotsAndLegacyBackups() async throws {
        fixture.server.on("/profile/usage/cloud-saves", json: #"""
        {"cloudSaves":[
          {"objectId":"1","shop":"steam","title":"Old","fileCount":2,"totalSizeBytes":10,"updatedAt":"2024-05-01T10:00:00Z","hostname":"pc"},
          {"objectId":"2","shop":"steam","title":" ","fileCount":1,"totalSizeBytes":5,"updatedAt":"2024-06-01T10:00:00Z"},
          {"objectId":"2","shop":"launchbox","recompilationSlug":"r","title":"Port","updatedAt":"2024-04-01T10:00:00Z"}]}
        """#)
        fixture.server.on("/profile/usage", json: #"""
        {"gameArtifacts":{
          "Old":{"objectId":"1","shop":"steam","artifactsLengthInBytes":99,"backupCount":3},
          "Zed":{"objectId":"9","shop":"steam","backupCount":1},
          "alpha":{"objectId":"8","shop":"steam","backupCount":2},
          "None":{"objectId":"7","shop":"steam","backupCount":0}}}
        """#)
        let games = try await repository().cloudGames()

        #expect(games.map(\.gameId) == ["steam:2", "steam:1", "launchbox:2", "steam:8", "steam:9"])
        #expect(games[0].title == "2")
        #expect(games[1].backups == CloudBackupsSummary(count: 3, sizeBytes: 99))
        #expect(games[1].snapshot?.hostname == "pc")
        #expect(games[2].backups == nil)
        #expect(games[3].snapshot == nil)
    }

    @Test func aFailedUsageLoadStillListsSnapshots() async throws {
        fixture.server.on("/profile/usage/cloud-saves", json: #"{"cloudSaves":[{"objectId":"1","shop":"steam"}]}"#)
        fixture.server.on("/profile/usage", status: 500, json: "{}")
        #expect(try await repository().cloudGames().count == 1)
    }

    @Test func snapshotPicksTheHighestVersion() async throws {
        fixture.server.on("/profile/cloud-saves/snapshots", json: #"[{"id":"a","version":1},{"id":"b","version":3,"fileCount":4},{"id":"c","version":3}]"#)
        let snapshot = try #require(try await repository().snapshot(gameId: "steam:5", recompilationSlug: "r"))
        #expect(snapshot.id == "b")
        #expect(snapshot.fileCount == 4)
        let request = try #require(fixture.server.requests(path: "/profile/cloud-saves/snapshots").first)
        #expect(request.query("shop") == "steam")
        #expect(request.query("objectId") == "5")
        #expect(request.query("recompilationSlug") == "r")
    }

    @Test func backupsAreOnlyForBackupShopsPinnedFirst() async throws {
        fixture.server.on("/profile/games/artifacts", json: #"""
        [{"id":"a","createdAt":"2024-05-01T10:00:00Z","label":" "},
         {"id":"b","createdAt":"2024-04-01T10:00:00Z","isFrozen":true,"label":"Boss"},
         {"id":"c","createdAt":"2024-06-01T10:00:00Z","hostname":"pc"}]
        """#)
        let repository = repository()
        #expect(try await repository.backups(gameId: "epic:1").isEmpty)
        let backups = try await repository.backups(gameId: "steam:1")
        #expect(backups.map(\.id) == ["b", "c", "a"])
        #expect(backups[0].label == "Boss")
        #expect(backups[2].label == nil)
    }

    @Test func pinResultsReadTheErrorBody() async throws {
        let repository = repository()
        fixture.server.on("/profile/games/artifacts/a/freeze", method: "PUT", status: 400, json: #"{"message":"game/frozen-artifact-limit-reached"}"#)
        fixture.server.on("/profile/games/artifacts/a", method: "DELETE", status: 400, json: #"{"message":"game/frozen-artifact-cannot-be-deleted"}"#)
        fixture.server.on("/profile/games/artifacts/a/unfreeze", method: "PUT", json: "{}")
        fixture.server.on("/profile/games/artifacts/b", method: "DELETE", status: 500, json: "{}")
        #expect(try await repository.setBackupPinned(backupId: "a", pinned: true) == .pinLimitReached)
        #expect(try await repository.deleteBackup(backupId: "a") == .pinnedCannotBeDeleted)
        #expect(try await repository.deleteBackup(backupId: "b") == .failed)
        let changes = Collected(repository.changes)
        try await Task.sleep(for: .milliseconds(50))
        #expect(try await repository.setBackupPinned(backupId: "a", pinned: false) == .done)
        try await waitUntil { changes.values.count == 1 }
    }

    @Test func renamingTrimsAndRefusesBlankLabels() async throws {
        let repository = repository()
        fixture.server.on("/profile/games/artifacts/a", method: "PUT", json: "{}")
        #expect(try await repository.renameBackup(backupId: "a", label: "   ") == false)
        #expect(try await repository.renameBackup(backupId: "a", label: "  " + String(repeating: "x", count: 300)))
        let label = fixture.server.requests(method: "PUT", path: "/profile/games/artifacts/a").first?.json["label"] as? String
        #expect(label?.count == 255)
    }

    @Test func emulatorSavesOnlyForClassicsAndThatObject() async throws {
        fixture.server.on("/profile/emulation-saves", json: #"""
        [{"id":"s1","objectId":"5","fileName":"a.sav","label":" "},{"id":"s2","objectId":"6","fileName":"b.sav"}]
        """#)
        let repository = repository()
        #expect(try await repository.emulatorSaves(gameId: "steam:5").isEmpty)
        let saves = try await repository.emulatorSaves(gameId: "launchbox:5")
        #expect(saves.map(\.id) == ["s1"])
        #expect(saves[0].name == "a.sav")
        #expect(saves[0].label == nil)
    }

    @Test func snapshotFilesResolveVariants() async throws {
        fixture.server.on("/profile/cloud-saves/snapshot-restore-manifest", json: #"""
        {"variants":[{"variantId":1,"kind":"steam-account","steamId64":"76561198000012345"},
                     {"variantId":"p","kind":"opaque-folder","concreteFolderId":"abcdef"}],
         "files":[{"variantId":1,"rawPath":"r","relativePath":"a\\b.sav","sizeBytes":7,"lastModifiedAt":"2024-05-01T10:00:00Z"},
                  {"variantId":"p","relativePath":"c"},{"variantId":99,"relativePath":"d"}]}
        """#)
        let files = try await repository().snapshotFiles(snapshotId: "s")
        #expect(files[0].variant == .steamAccount(lastDigits: "2345"))
        #expect(files[0].relativePath == "a/b.sav")
        #expect(files[0].modifiedAt == 1_714_557_600_000)
        #expect(files[1].variant == .profile(lastDigits: "cdef"))
        #expect(files[2].variant == .default)
    }

    @Test func giftAndAccept() async throws {
        fixture.server.on("/cloud-gifts/g", json: #"{"id":"g","durationMonths":3,"message":" ","status":"PENDING_ACCEPTANCE","buyer":{"id":"U","displayName":"Kael"}}"#)
        fixture.server.on("/cloud-gifts/g/accept", method: "POST", json: "{}")
        let repository = repository()
        let gift = try await repository.gift(giftId: "g")
        #expect(gift.months == 3)
        #expect(gift.messageHtml == nil)
        #expect(gift.pendingAcceptance)
        #expect(gift.buyer?.displayName == "Kael")
        #expect(try await repository.acceptGift(giftId: "g"))
        #expect(try await repository.acceptGift(giftId: "nope") == false)
    }

    @Test func deletingASnapshotAnnouncesAChange() async throws {
        fixture.server.on("/profile/cloud-saves/snapshots", method: "DELETE", json: "{}")
        let repository = repository()
        let changes = Collected(repository.changes)
        try await Task.sleep(for: .milliseconds(50))
        #expect(try await repository.deleteSnapshot(gameId: "steam:1", recompilationSlug: nil))
        try await waitUntil { changes.values.count == 1 }
    }
}
