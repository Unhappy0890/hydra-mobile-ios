import Foundation
import HydraData
import HydraModel
import Observation

enum RecompLoad<Value> {
    case loading
    case failed
    case notFound
    case ready(Value)

    var value: Value? {
        if case let .ready(value) = self { value } else { nil }
    }

    var isLoading: Bool {
        if case .loading = self { true } else { false }
    }
}

enum RecompilationTab: Int, CaseIterable { case overview, releases }

struct ReleaseEntry: Hashable {
    var release: RecompilationRelease
    var notes: MarkdownDocument?
}

struct RecompilationUiState {
    var tab: RecompilationTab = .overview
    var details: RecompLoad<RecompilationDetails> = .loading
    /// The README, nil inside `.ready` when the project has none.
    var readme: RecompLoad<MarkdownDocument?> = .loading
    var releases: RecompLoad<[ReleaseEntry]> = .loading
}

/// Android's `RecompilationViewModel`.
@MainActor @Observable
final class RecompilationViewModel {
    private(set) var uiState = RecompilationUiState()
    /// This project's game in the library, if it's there (Android's `libraryEntry`).
    private(set) var libraryEntry: LibraryGame?

    let objectId: String
    let slug: String
    @ObservationIgnored private let repository: any RecompilationsRepository
    @ObservationIgnored private let library: any LibraryRepository
    @ObservationIgnored private let languageTag: String
    @ObservationIgnored private var loadJob: Task<Void, Never>?
    @ObservationIgnored private var releasesJob: Task<Void, Never>?
    @ObservationIgnored private var started = false

    init(
        objectId: String,
        slug: String,
        repository: any RecompilationsRepository,
        library: any LibraryRepository,
        languageTag: String = Locale.current.identifier(.bcp47)
    ) {
        self.objectId = objectId
        self.slug = slug
        self.repository = repository
        self.library = library
        self.languageTag = languageTag
    }

    func start() async {
        if !started {
            started = true
            load()
        }
        let gameId = Game.id(shop: LibraryGame.classicsShop, objectId: objectId)
        for await games in library.games() {
            libraryEntry = games.first { $0.includes(gameId: gameId) }
        }
    }

    func load() {
        loadJob?.cancel()
        releasesJob?.cancel()
        uiState.details = .loading
        uiState.readme = .loading
        uiState.releases = .loading
        loadJob = Task {
            async let details: Void = loadDetails()
            async let readme: Void = loadReadme()
            async let releases: Void = fetchReleases()
            _ = await (details, readme, releases)
        }
    }

    func loadReleases() {
        releasesJob?.cancel()
        uiState.releases = .loading
        releasesJob = Task { await fetchReleases() }
    }

    func selectTab(_ tab: RecompilationTab) { uiState.tab = tab }

    private func loadDetails() async {
        let details = await recompLoad { try await repository.details(objectId: objectId, slug: slug) }
        if !Task.isCancelled { uiState.details = details }
    }

    private func loadReadme() async {
        let readme: RecompLoad<MarkdownDocument?> = await recompLoad {
            let readme = try await repository.readme(objectId: objectId, slug: slug, language: languageTag)
            guard let markdown = readme.markdown else { return nil }
            return await Self.parse(markdown)
        }
        if !Task.isCancelled { uiState.readme = readme }
    }

    private func fetchReleases() async {
        let releases: RecompLoad<[ReleaseEntry]> = await recompLoad {
            var entries: [ReleaseEntry] = []
            for release in try await repository.releases(objectId: objectId, slug: slug) {
                var notes: MarkdownDocument?
                if let markdown = release.notesMarkdown { notes = await Self.parse(markdown) }
                entries.append(ReleaseEntry(release: release, notes: notes))
            }
            return entries
        }
        if !Task.isCancelled { uiState.releases = releases }
    }

    /// Parsed off the main actor, like Android's `Dispatchers.Default`.
    @concurrent private static func parse(_ markdown: String) async -> MarkdownDocument {
        MarkdownDocument(markdown)
    }
}

@MainActor private func recompLoad<T>(_ block: () async throws -> T) async -> RecompLoad<T> {
    do {
        return .ready(try await block())
    } catch {
        if error is CancellationError || Task.isCancelled { return .loading }
        return LoadState<Void>.failed(error).isNotFound ? .notFound : .failed
    }
}
