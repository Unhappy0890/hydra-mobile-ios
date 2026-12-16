import Foundation
import HydraData
import HydraModel
import Testing
@testable import RecompilationsFeature

private func paragraphs(_ blocks: [MarkdownBlock]) -> [String] { blocks.map { String($0.text.characters) } }

@Suite struct MarkdownTests {
    @Test func headingsParagraphsAndRules() {
        let document = MarkdownDocument("# Title\n\nSome *text* here.\n\n---\n\n## Next")
        #expect(document.blocks.count == 4)
        #expect(document.blocks[0].kind == .heading(level: 1))
        #expect(String(document.blocks[0].text.characters) == "Title")
        #expect(document.blocks[1].kind == .paragraph)
        #expect(String(document.blocks[1].text.characters) == "Some text here.")
        #expect(document.blocks[2].kind == .rule)
        #expect(document.blocks[3].kind == .heading(level: 2))
    }

    @Test func listIsOneTopLevelBlockWithMarkers() {
        let document = MarkdownDocument("- one\n- two\n\n1. first\n2. second")
        #expect(document.blocks.count == 4)
        #expect(Set(document.blocks.map(\.top)) == [0, 1])
        #expect(document.blocks.map(\.listMarker) == ["•", "•", "1.", "2."])
        #expect(paragraphs(document.blocks) == ["one", "two", "first", "second"])
    }

    @Test func codeBlockKeepsItsText() {
        let document = MarkdownDocument("```\nlet a = 1\nlet b = 2\n```")
        #expect(document.blocks.count == 1)
        #expect(document.blocks[0].kind == .code)
        #expect(String(document.blocks[0].text.characters) == "let a = 1\nlet b = 2")
    }

    @Test func htmlBlocksAreDropped() {
        let source = "<p align=\"center\">\n  <img src=\"logo.png\">\n</p>\n\n<!-- hidden\nstill hidden -->\n\nReal text.\n\n```html\n<div>kept</div>\n```"
        let document = MarkdownDocument(source)
        #expect(document.blocks.count == 2)
        #expect(String(document.blocks[0].text.characters) == "Real text.")
        #expect(String(document.blocks[1].text.characters) == "<div>kept</div>")
    }

    @Test func inlineTagsGoButAutolinksStay() {
        let document = MarkdownDocument("Hello <b>there</b> <br> see <https://hydra.io>")
        let text = String(document.blocks[0].text.characters)
        #expect(text.hasPrefix("Hello there"))
        #expect(text.hasSuffix("https://hydra.io"))
        #expect(!text.contains("<b>") && !text.contains("<br>"))
    }

    @Test func imagesBecomeTheirOwnBlock() {
        let document = MarkdownDocument("Look:\n\n![shot](https://x.io/a.png)")
        #expect(document.blocks.last?.kind == .image(url: "https://x.io/a.png", alt: "shot"))
    }

    @Test func tablesCollectRows() {
        let document = MarkdownDocument("| a | b |\n|---|---|\n| 1 | 2 |")
        guard case let .table(rows) = document.blocks.first?.kind else {
            Issue.record("no table")
            return
        }
        #expect(rows.map { $0.map { String($0.characters) } } == [["a", "b"], ["1", "2"]])
    }

    @Test func previewStopsAfterEightTopLevelBlocks() {
        let short = MarkdownDocument((1...8).map { "Paragraph \($0)" }.joined(separator: "\n\n"))
        #expect(!short.isTruncated)
        #expect(short.previewBlocks.count == 8)
        let long = MarkdownDocument((1...9).map { "Paragraph \($0)" }.joined(separator: "\n\n"))
        #expect(long.isTruncated)
        #expect(long.previewBlocks.count == 8)
    }

    @Test func htmlOnlyTailDoesNotTruncate() {
        let document = MarkdownDocument((1...8).map { "P\($0)" }.joined(separator: "\n\n") + "\n\n<div>badge</div>")
        #expect(!document.isTruncated)
    }

    @Test func quotesAreMarked() {
        let document = MarkdownDocument("> wise words")
        #expect(document.blocks[0].inQuote)
    }
}

/// Counts README requests, and can hold them until a test lets go.
private final class ReadmeGate: @unchecked Sendable {
    var calls = 0
    var hold = true
}

/// A repository that fails the way a test says.
private struct StubRecompilations: RecompilationsRepository {
    var base = FakeRecompilationsRepository()
    var detailsError: (any Error)?
    var readmeMarkdown: String?? = .none
    var releasesError: (any Error)?
    var readmeGate: ReadmeGate?
    struct Boom: Error {}

    var enabled: AsyncStream<Bool> { base.enabled }
    var currentEnabled: Bool { base.currentEnabled }
    func forGame(gameId: String) async throws -> [RecompilationSummary] { try await base.forGame(gameId: gameId) }
    func details(objectId: String, slug: String) async throws -> RecompilationDetails {
        if let detailsError { throw detailsError }
        return try await base.details(objectId: objectId, slug: slug)
    }
    func readme(objectId: String, slug: String, language: String) async throws -> RecompilationReadme {
        if let readmeGate {
            readmeGate.calls += 1
            while readmeGate.hold { try await Task.sleep(for: .milliseconds(5)) }
        }
        if let readmeMarkdown { return RecompilationReadme(markdown: readmeMarkdown, translatedTo: nil) }
        return try await base.readme(objectId: objectId, slug: slug, language: language)
    }
    func releases(objectId: String, slug: String) async throws -> [RecompilationRelease] {
        if let releasesError { throw releasesError }
        return try await base.releases(objectId: objectId, slug: slug)
    }
}

@MainActor
private func wait(_ condition: () -> Bool) async {
    for _ in 0..<400 where !condition() { try? await Task.sleep(for: .milliseconds(5)) }
}

@MainActor
private func model(_ repo: StubRecompilations, library: FakeLibraryRepository = FakeLibraryRepository()) -> RecompilationViewModel {
    RecompilationViewModel(objectId: "292030", slug: "witcher3-native", repository: repo, library: library, languageTag: "en-US")
}

@Suite @MainActor struct RecompilationViewModelTests {
    @Test func loadsEverything() async {
        let model = model(StubRecompilations())
        let task = Task { await model.start() }
        await wait { !model.uiState.details.isLoading && !model.uiState.readme.isLoading && !model.uiState.releases.isLoading }
        #expect(model.uiState.details.value?.summary.name == "The Witcher 3 Native")
        #expect((model.uiState.readme.value ?? nil) != nil)
        #expect(model.uiState.releases.value?.map(\.release.tag) == ["v1.32", "v1.31"])
        #expect(model.uiState.releases.value?[0].notes != nil)
        #expect(model.uiState.releases.value?[1].notes == nil)
        task.cancel()
    }

    @Test func notFoundAndFailureAreTold() async {
        let missing = model(StubRecompilations(detailsError: NotFoundError("gone")))
        let broken = model(StubRecompilations(detailsError: StubRecompilations.Boom()))
        let tasks = [Task { await missing.start() }, Task { await broken.start() }]
        await wait { !missing.uiState.details.isLoading && !broken.uiState.details.isLoading }
        if case .notFound = missing.uiState.details {} else { Issue.record("expected notFound") }
        if case .failed = broken.uiState.details {} else { Issue.record("expected failed") }
        tasks.forEach { $0.cancel() }
    }

    @Test func readmeWithoutMarkdownIsReadyButEmpty() async {
        let model = model(StubRecompilations(readmeMarkdown: .some(nil)))
        let task = Task { await model.start() }
        await wait { !model.uiState.readme.isLoading }
        guard case let .ready(document) = model.uiState.readme else {
            Issue.record("expected ready")
            return
        }
        #expect(document == nil)
        task.cancel()
    }

    @Test func releasesRetryIndependently() async {
        var repo = StubRecompilations(releasesError: StubRecompilations.Boom())
        let model1 = model(repo)
        let task = Task { await model1.start() }
        await wait { !model1.uiState.releases.isLoading }
        if case .failed = model1.uiState.releases {} else { Issue.record("expected failed") }
        #expect(model1.uiState.details.value != nil)
        repo.releasesError = nil
        task.cancel()
        let model2 = model(repo)
        let task2 = Task { await model2.start() }
        await wait { model2.uiState.releases.value != nil }
        #expect(model2.uiState.releases.value?.count == 2)
        task2.cancel()
    }

    @Test func tabSelection() {
        let model = model(StubRecompilations())
        #expect(model.uiState.tab == .overview)
        model.selectTab(.releases)
        #expect(model.uiState.tab == .releases)
    }

    @Test func libraryEntryFollowsTheClassicsGame() async {
        let game = Game(id: "launchbox:292030", title: "Witcher", coverUrl: "")
        let entry = LibraryGame(
            game: game, playtimeMinutes: 90, lastPlayedAt: nil, achievementsUnlocked: 0,
            achievementsTotal: 0, isFavorite: false, collectionIds: []
        )
        let model = model(StubRecompilations(), library: FakeLibraryRepository(games: [entry]))
        let task = Task { await model.start() }
        await wait { model.libraryEntry != nil }
        #expect(model.libraryEntry?.playtimeMinutes == 90)
        task.cancel()
    }

    /// A pushed screen covers it while the README is still loading: that request is dropped, and
    /// coming back asks for the README again but keeps the details and releases it already has.
    @Test func leavingMidLoadRestartsOnlyWhatWasMissing() async {
        let gate = ReadmeGate()
        let model = model(StubRecompilations(readmeGate: gate))
        let shown = Task { await model.start() }
        await wait { model.uiState.details.value != nil && model.uiState.releases.value != nil && gate.calls == 1 }
        shown.cancel()
        await shown.value
        #expect(model.uiState.readme.isLoading)
        gate.hold = false
        let back = Task { await model.start() }
        await wait { !model.uiState.readme.isLoading }
        #expect(gate.calls == 2)
        #expect((model.uiState.readme.value ?? nil) != nil)
        #expect(model.uiState.details.value != nil)
        back.cancel()
    }

    /// Back from Reviews or the game page: everything is still there and nothing is fetched again
    /// (Android loads once, in the ViewModel's init).
    @Test func returningAfterLoadFetchesNothing() async {
        let gate = ReadmeGate()
        gate.hold = false
        let model = model(StubRecompilations(readmeGate: gate))
        model.selectTab(.releases)
        let shown = Task { await model.start() }
        await wait { !model.uiState.details.isLoading && !model.uiState.readme.isLoading && !model.uiState.releases.isLoading }
        shown.cancel()
        await shown.value
        let back = Task { await model.start() }
        await Task.yield()
        #expect(model.uiState.details.value != nil)
        #expect(model.uiState.releases.value?.count == 2)
        #expect(model.uiState.tab == .releases)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(gate.calls == 1)
        back.cancel()
    }
}
