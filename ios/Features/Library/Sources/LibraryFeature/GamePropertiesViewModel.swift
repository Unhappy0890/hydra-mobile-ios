import Foundation
import Observation
import HydraData
import HydraModel

enum ArtworkOptionsState: Equatable {
    case loading
    case failed
    case loaded([ArtworkOption])
}

/// The Customization part of a library game's Properties: SteamGridDB picks, uploads and resets.
@MainActor @Observable
final class GamePropertiesViewModel {
    private(set) var options: [ArtworkKind: ArtworkOptionsState] = [:]
    private(set) var isBusy = false
    /// Custom artwork only syncs to the account with Hydra Cloud.
    private(set) var canSaveArtwork = false
    private(set) var messages: [LibraryMessage] = []

    private let library: any LibraryRepository
    private let profile: any ProfileRepository

    init(library: any LibraryRepository, profile: any ProfileRepository) {
        self.library = library
        self.profile = profile
    }

    func start() async {
        for await me in profile.me() { canSaveArtwork = me.user.isCloudSubscriber }
    }

    func takeMessages() -> [LibraryMessage] {
        defer { messages = [] }
        return messages
    }

    /// Loads `kind`'s SteamGridDB choices unless they're loaded or loading. The request outlives a
    /// switch to another kind, as Android's `viewModelScope` launch does, so switching back and
    /// forth never leaves a kind marked failed by a cancelled request.
    @discardableResult
    func load(gameId: String, kind: ArtworkKind, refresh: Bool = false) -> Task<Void, Never>? {
        let current = options[kind]
        if !refresh, current == .loading { return nil }
        if !refresh, case .loaded = current { return nil }
        options[kind] = .loading
        return Task { [library] in
            let loaded = try? await library.artworkOptions(gameId: gameId, kind: kind)
            options[kind] = loaded.flatMap { $0 }.map(ArtworkOptionsState.loaded) ?? .failed
        }
    }

    func select(gameId: String, kind: ArtworkKind, option: ArtworkOption) async {
        await save(ok: String(localized: "Artwork updated", bundle: #bundle)) { try await self.library.setArtwork(gameId: gameId, kind: kind, option: option) }
    }

    func upload(gameId: String, kind: ArtworkKind, bytes: Data, mimeType: String) async {
        await save(ok: String(localized: "Artwork updated", bundle: #bundle)) {
            try await self.library.uploadArtwork(gameId: gameId, kind: kind, bytes: bytes, mimeType: mimeType)
        }
    }

    func reportUploadFailed() {
        messages.append(LibraryMessage(text: String(localized: "Failed to update assets", bundle: #bundle), style: .failure))
    }

    func reset(gameId: String, kind: ArtworkKind) async {
        await save(ok: String(localized: "Artwork reset to default", bundle: #bundle)) { try await self.library.resetArtwork(gameId: gameId, kind: kind) }
    }

    private func save(ok: String, _ request: () async throws -> Bool) async {
        if isBusy { return }
        isBusy = true
        let saved = (try? await request()) ?? false
        isBusy = false
        messages.append(saved ? LibraryMessage(text: ok, style: .success) : LibraryMessage(text: String(localized: "Failed to update assets", bundle: #bundle), style: .failure))
    }
}
