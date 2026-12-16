#if DEBUG
import Foundation

/// `-HydraOpen <feature>.<state>` (Debug only): opens a state that's normally behind a tap, once
/// per launch, so it can be screenshotted. The states this feature supports are listed at the top
/// of `CloudSavesScreen.swift`.
@MainActor
enum DebugOpen {
    private static var opened: Set<String> = []

    /// True the first time it's asked for the state the launch arguments name.
    static func take(_ state: String) -> Bool {
        guard UserDefaults.standard.string(forKey: "HydraOpen") == state, !opened.contains(state) else { return false }
        opened.insert(state)
        return true
    }
}
#endif

#if DEBUG
import HydraData
import HydraModel

/// `-HydraOpen cloud.<state>` for the load states the fakes never reach. Wraps the screens'
/// repository (not the gift prompt's), changing only what the state needs.
struct DebugCloudRepository: CloudRepository {
    enum Mode: String {
        case loading = "cloud.loading"
        case failed = "cloud.failed"
        case empty = "cloud.empty"
        case inactive = "cloud.inactive"
        case giftHandled = "cloud.giftHandled"
        case filesLoading = "cloud.filesLoading"
        case filesFailed = "cloud.filesFailed"
    }

    let inner: any CloudRepository
    let mode: Mode

    static func wrap(_ inner: any CloudRepository) -> any CloudRepository {
        guard let state = UserDefaults.standard.string(forKey: "HydraOpen"), let mode = Mode(rawValue: state) else { return inner }
        return DebugCloudRepository(inner: inner, mode: mode)
    }

    private func load<T>(_ empty: T, _ real: () async throws -> T) async throws -> T {
        switch mode {
        case .loading:
            try await Task.sleep(for: .seconds(86_400))
            return empty
        case .failed: throw URLError(.notConnectedToInternet)
        case .empty: return empty
        default: return try await real()
        }
    }

    var cloudActive: AsyncStream<Bool> {
        guard mode == .inactive else { return inner.cloudActive }
        return AsyncStream { $0.yield(false) }
    }
    var currentCloudActive: Bool { mode == .inactive ? false : inner.currentCloudActive }
    var changes: AsyncStream<Void> { inner.changes }

    func cloudGames() async throws -> [CloudGame] { try await load([]) { try await inner.cloudGames() } }
    func snapshot(gameId: String, recompilationSlug: String?) async throws -> CloudSnapshot? {
        try await load(nil) { try await inner.snapshot(gameId: gameId, recompilationSlug: recompilationSlug) }
    }
    func backups(gameId: String) async throws -> [CloudBackup] { try await load([]) { try await inner.backups(gameId: gameId) } }
    func emulatorSaves(gameId: String) async throws -> [EmulatorSave] {
        try await load([]) { try await inner.emulatorSaves(gameId: gameId) }
    }
    func snapshotFiles(snapshotId: String) async throws -> [CloudSnapshotFile] {
        switch mode {
        case .filesLoading:
            try await Task.sleep(for: .seconds(86_400))
            return []
        case .filesFailed: throw URLError(.notConnectedToInternet)
        default: return try await inner.snapshotFiles(snapshotId: snapshotId)
        }
    }
    func gift(giftId: String) async throws -> CloudGift {
        var gift = try await load(nil) { try await inner.gift(giftId: giftId) as CloudGift? }
            ?? CloudGift(id: giftId, months: 1, messageHtml: nil, buyer: nil, pendingAcceptance: false)
        if mode == .giftHandled { gift.pendingAcceptance = false }
        return gift
    }

    func deleteSnapshot(gameId: String, recompilationSlug: String?) async throws -> Bool {
        try await inner.deleteSnapshot(gameId: gameId, recompilationSlug: recompilationSlug)
    }
    func renameEmulatorSave(saveId: String, label: String) async throws -> Bool { try await inner.renameEmulatorSave(saveId: saveId, label: label) }
    func deleteEmulatorSave(saveId: String) async throws -> Bool { try await inner.deleteEmulatorSave(saveId: saveId) }
    func renameBackup(backupId: String, label: String) async throws -> Bool { try await inner.renameBackup(backupId: backupId, label: label) }
    func setBackupPinned(backupId: String, pinned: Bool) async throws -> CloudBackupResult {
        try await inner.setBackupPinned(backupId: backupId, pinned: pinned)
    }
    func deleteBackup(backupId: String) async throws -> CloudBackupResult { try await inner.deleteBackup(backupId: backupId) }
    func acceptGift(giftId: String) async throws -> Bool { try await inner.acceptGift(giftId: giftId) }
}
#endif
