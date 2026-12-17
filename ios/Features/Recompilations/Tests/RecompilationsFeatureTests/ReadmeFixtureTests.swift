import Foundation
import Testing
@testable import RecompilationsFeature

private func texts(_ document: MarkdownDocument) -> [String] { document.blocks.map { String($0.text.characters) } }

private func block(_ document: MarkdownDocument, startingWith prefix: String) -> MarkdownBlock? {
    document.blocks.first { String($0.text.characters).hasPrefix(prefix) }
}

/// The parser against READMEs shaped like real recompilation projects' (`ReadmeFixtures`).
@Suite struct ReadmeFixtureTests {
    @Test func zelda64() throws {
        let document = MarkdownDocument(ReadmeFixtures.zelda64)
        let all = texts(document)
        #expect(document.blocks.first?.kind == .heading(level: 1))
        // Bold and links inside headings keep their words, without the markup.
        #expect(all.contains("Check out the latest release here."))
        #expect(all.contains { $0.hasPrefix("This repository and its releases do not contain game assets.") })
        // The sponsor <div> goes, but the paragraph between its blank lines is Markdown (CommonMark).
        #expect(!all.contains { $0.contains("<") || $0.contains("picture") || $0.contains("srcset") })
        #expect(all.contains { $0.hasPrefix("Thank you Blaze for supporting") })
        // Nested table of contents: two levels, one top-level block.
        let toc = document.blocks.filter { $0.listMarker != nil && ["Features", "Plug and Play", "Fully Intact N64 Effects"].contains(String($0.text.characters)) }
        #expect(toc.map(\.listDepth) == [1, 2, 2])
        #expect(Set(toc.map(\.top)).count == 1)
        // A soft line break joins the lines of one paragraph.
        let plug = try #require(block(document, startingWith: "Simply provide"))
        #expect(String(plug.text.characters).contains("playing!"))
        #expect(String(plug.text.characters).contains("Other versions"))
        #expect(document.isTruncated)
        #expect(Set(document.previewBlocks.map(\.top)) == Set(0..<8))
    }

    @Test func sm64() throws {
        let document = MarkdownDocument(ReadmeFixtures.sm64)
        let markers = document.blocks.compactMap(\.listMarker)
        // The bullets under "2." aren't indented enough to nest, so "3." starts a new list that
        // still counts from 3.
        #expect(markers == ["•", "•", "1.", "2.", "•", "•", "•", "3.", "4."])
        let gcc = try #require(block(document, startingWith: "64-bit"))
        #expect(String(gcc.text.characters).contains("pacman -S git make python3 mingw-w64-x86_64-gcc"))
        // Angle brackets inside inline code are text, not tags.
        #expect(texts(document).contains { $0.contains("baserom.<VERSION>.z64") })
        let tree = try #require(document.blocks.first { $0.kind == .code })
        #expect(String(tree.text.characters).hasPrefix("sm64\n├── actors"))
        #expect(String(tree.text.characters).hasSuffix("└── tools: build tools"))
    }

    @Test func shipOfHarkinian() throws {
        let document = MarkdownDocument(ReadmeFixtures.soh)
        let all = texts(document)
        // Only the dark-theme title picture.
        let images = document.blocks.compactMap { if case let .image(url, _) = $0.kind { url } else { nil } }
        #expect(images == ["docs/shiptitle.darkmode.png#gh-dark-mode-only"])
        let bash = try #require(document.blocks.first { $0.kind == .code })
        #expect(String(bash.text.characters).hasPrefix("# imgui.ini"))
        // <details> and <summary> go; the Markdown between them stays.
        #expect(all.contains("Read the building guide."))
        #expect(!all.contains { $0.contains("Build instructions") })
        // A one-line comment ends where it closes: the paragraph after it stays.
        #expect(all.contains("Built with love by the HarbourMasters."))
        #expect(!all.contains { $0.contains("badges below") || $0.contains("libultraship") })
        guard case let .table(rows) = try #require(document.blocks.first { if case .table = $0.kind { true } else { false } }).kind else { return }
        #expect(rows.map { $0.map { String($0.characters) } } == [
            ["Platform", "Status"],
            ["Windows", "Windows"],
            ["macOS", "Testing & signing"],
        ])
    }

    @Test func unleashedRecomp() throws {
        let document = MarkdownDocument(ReadmeFixtures.unleashed)
        let all = texts(document)
        // The centred logo goes; the rule under it stays.
        #expect(document.blocks.first?.kind == .rule)
        let caution = try #require(block(document, startingWith: "[!CAUTION]"))
        #expect(caution.inQuote)
        let depths = document.blocks.filter { $0.listMarker == "•" }.map(\.listDepth)
        #expect(depths == [1, 2, 2, 1, 2, 3, 2])
        #expect(document.blocks.compactMap(\.listMarker).filter { $0.hasSuffix(".") } == ["1.", "2."])
        // A lone <img> straight after a heading is an HTML block.
        #expect(!all.contains { $0.contains("HighResolutionSupport") })
        #expect(all.contains("Supports any resolution your hardware can handle."))
        // A <div> cuts into the paragraph above it and runs to the blank line.
        #expect(!all.contains("Gallery"))
        #expect(all.last == "Thanks to everyone who tested it.")
    }

    @Test func htmlBlockEndings() {
        let source = """
        <script>
        let x = 1

        alert(x)
        </script>
        After script.

        <pre>

        spaced
        </pre>
        After pre.

        <?php echo 1; ?>
        After php.
        """
        #expect(texts(MarkdownDocument(source)) == ["After script.", "After pre.", "After php."])
    }
}
