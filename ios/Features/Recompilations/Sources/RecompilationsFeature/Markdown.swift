import Foundation

/// A parsed README or release note: the blocks of a Markdown text, ready to draw. Android parses
/// into a `mikepenz` AST; iOS reads Foundation's block-aware Markdown (`AttributedString`), which
/// marks each run with its paragraph, heading, list item, quote, code block or table cell.
struct MarkdownDocument: Sendable, Hashable {
    /// How many top-level blocks a collapsed document shows (Android's `PREVIEW_BLOCKS`).
    static let previewBlocks = 8

    var blocks: [MarkdownBlock]

    init(_ markdown: String) {
        blocks = MarkdownParser.parse(markdown)
    }

    /// The blocks of the first `previewBlocks` top-level blocks (Android's `previewNodes`).
    var previewBlocks: [MarkdownBlock] { blocks.filter { $0.top < Self.previewBlocks } }

    /// More top-level blocks than the preview shows.
    var isTruncated: Bool { blocks.contains { $0.top >= Self.previewBlocks } }
}

struct MarkdownBlock: Sendable, Hashable, Identifiable {
    enum Kind: Sendable, Hashable {
        case paragraph
        case heading(level: Int)
        case code
        case image(url: String, alt: String)
        case rule
        /// Rows of cells; the first row is the header.
        case table(rows: [[AttributedString]])
    }

    var id: Int
    /// Which top-level block of the document this belongs to (a list is one, however many items).
    var top: Int
    var kind: Kind
    var text = AttributedString()
    /// The bullet or number in front of a list item's first block.
    var listMarker: String?
    /// How deep in lists this block sits.
    var listDepth = 0
    var inQuote = false
}

enum MarkdownParser {
    static func parse(_ markdown: String) -> [MarkdownBlock] {
        let source = dropHTMLBlocks(markdown)
        let options = AttributedString.MarkdownParsingOptions(
            allowsExtendedAttributes: false,
            interpretedSyntax: .full,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        guard let parsed = try? AttributedString(markdown: source, options: options) else {
            let plain = source.trimmingCharacters(in: .whitespacesAndNewlines)
            return plain.isEmpty ? [] : [MarkdownBlock(id: 0, top: 0, kind: .paragraph, text: AttributedString(plain))]
        }
        var builder = Builder()
        for run in parsed.runs { builder.add(run, in: parsed) }
        return builder.finish()
    }

    private struct Builder {
        var blocks: [MarkdownBlock] = []
        var tops: [Int: Int] = [:]
        var current: (leaf: Int, block: MarkdownBlock)?
        var table: (identity: Int, block: MarkdownBlock, rows: [Int: [Int: AttributedString]])?
        var markedItems: Set<Int> = []

        mutating func add(_ run: AttributedString.Runs.Run, in text: AttributedString) {
            let components = run.presentationIntent?.components ?? []
            let top = components.last.map { topOrdinal($0.identity) } ?? topOrdinal(-1)
            var slice = AttributedString(text[run.range])
            slice.link = nil
            slice.presentationIntent = nil
            slice.imageURL = nil

            if let table = components.first(where: { if case .table = $0.kind { true } else { false } }) {
                addTableCell(slice, components: components, table: table, top: top)
                return
            }
            flushTable()

            if let url = run.imageURL {
                flushCurrent()
                var block = context(MarkdownBlock(id: 0, top: top, kind: .image(url: url.absoluteString, alt: String(slice.characters))), components)
                block.id = blocks.count
                blocks.append(block)
                return
            }
            let leaf = components.first
            let leafID = leaf?.identity ?? -1
            if let current, current.leaf == leafID {
                self.current?.block.text += slice
                return
            }
            flushCurrent()
            var block = context(MarkdownBlock(id: 0, top: top, kind: kind(of: leaf), text: slice), components)
            if let item = components.first(where: { if case .listItem = $0.kind { true } else { false } }),
               markedItems.insert(item.identity).inserted {
                block.listMarker = marker(for: item, in: components)
            }
            current = (leafID, block)
            if case .thematicBreak = leaf?.kind { flushCurrent() }
        }

        private mutating func addTableCell(_ slice: AttributedString, components: [PresentationIntent.IntentType], table: PresentationIntent.IntentType, top: Int) {
            if self.table?.identity != table.identity {
                flushCurrent()
                flushTable()
                self.table = (table.identity, MarkdownBlock(id: 0, top: top, kind: .rule), [:])
            }
            var row = 0
            var column = 0
            for component in components {
                switch component.kind {
                case .tableHeaderRow: row = 0
                case let .tableRow(index): row = index + 1
                case let .tableCell(index): column = index
                default: break
                }
            }
            self.table?.rows[row, default: [:]][column, default: AttributedString()] += slice
        }

        private mutating func flushTable() {
            guard let table else { return }
            self.table = nil
            let rows = table.rows.keys.sorted().map { row -> [AttributedString] in
                let cells = table.rows[row] ?? [:]
                return (0...(cells.keys.max() ?? 0)).map { cells[$0] ?? AttributedString() }
            }
            var block = table.block
            block.id = blocks.count
            block.kind = .table(rows: rows)
            blocks.append(block)
        }

        private mutating func flushCurrent() {
            guard var done = current?.block else { return }
            current = nil
            if case .code = done.kind {
                var trimmed = String(done.text.characters)
                while trimmed.hasSuffix("\n") { trimmed.removeLast() }
                done.text = AttributedString(trimmed)
            } else {
                done.text = done.text.trimmed()
            }
            if case .rule = done.kind {} else if done.text.characters.isEmpty { return }
            done.id = blocks.count
            blocks.append(done)
        }

        mutating func finish() -> [MarkdownBlock] {
            flushCurrent()
            flushTable()
            return blocks
        }

        private mutating func topOrdinal(_ identity: Int) -> Int {
            if let ordinal = tops[identity] { return ordinal }
            let ordinal = tops.count
            tops[identity] = ordinal
            return ordinal
        }

        private func kind(of leaf: PresentationIntent.IntentType?) -> MarkdownBlock.Kind {
            switch leaf?.kind {
            case let .header(level): .heading(level: level)
            case .codeBlock: .code
            case .thematicBreak: .rule
            default: .paragraph
            }
        }

        private func context(_ block: MarkdownBlock, _ components: [PresentationIntent.IntentType]) -> MarkdownBlock {
            var block = block
            for component in components {
                switch component.kind {
                case .orderedList, .unorderedList: block.listDepth += 1
                case .blockQuote: block.inQuote = true
                default: break
                }
            }
            return block
        }

        private func marker(for item: PresentationIntent.IntentType, in components: [PresentationIntent.IntentType]) -> String {
            guard case let .listItem(ordinal) = item.kind else { return "•" }
            let parent = components.drop { $0.identity != item.identity }.dropFirst().first
            if case .orderedList = parent?.kind { return "\(ordinal)." }
            return "•"
        }
    }

    /// Android hides `HTML_BLOCK` nodes (centered logos, badges, `<details>`): this drops them from
    /// the source, CommonMark-style. A block starts after a blank line; one of the block-level tags,
    /// or a lone tag on its line, or a comment, runs to the next blank line. Code fences are left alone.
    static func dropHTMLBlocks(_ markdown: String) -> String {
        var kept: [Substring] = []
        var fence: String?
        var atBlockStart = true
        var skipping = false
        var inComment = false
        for line in markdown.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if skipping {
                if inComment {
                    if trimmed.contains("-->") { inComment = false; skipping = false; atBlockStart = false }
                    continue
                }
                if trimmed.isEmpty { skipping = false; atBlockStart = true; kept.append(line) }
                continue
            }
            if let open = fence {
                if trimmed.hasPrefix(open) { fence = nil }
                kept.append(line)
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                fence = String(trimmed.prefix(3))
                atBlockStart = false
                kept.append(line)
                continue
            }
            if trimmed.isEmpty {
                atBlockStart = true
                kept.append(line)
                continue
            }
            if atBlockStart, startsHTMLBlock(String(line)) {
                skipping = true
                if trimmed.hasPrefix("<!--"), !trimmed.dropFirst(4).contains("-->") { inComment = true }
                continue
            }
            atBlockStart = false
            // Inline tags (an `<img>` between words, `<br>`, `<b>`) would show as raw text.
            kept.append(line.contains("`") ? line : Substring(line.replacing(inlineTag, with: "")))
        }
        return kept.joined(separator: "\n")
    }

    private static var inlineTag: Regex<(Substring, Substring?)> { /<\/?[A-Za-z][A-Za-z0-9-]*(\s[^<>]*)?\/?>/ }

    private static let blockTags = [
        "address", "article", "aside", "base", "basefont", "blockquote", "body", "caption", "center", "col",
        "colgroup", "dd", "details", "dialog", "dir", "div", "dl", "dt", "fieldset", "figcaption", "figure",
        "footer", "form", "frame", "frameset", "h1", "h2", "h3", "h4", "h5", "h6", "head", "header", "hr",
        "html", "iframe", "legend", "li", "link", "main", "menu", "menuitem", "nav", "noframes", "ol",
        "optgroup", "option", "p", "param", "search", "section", "summary", "table", "tbody", "td", "tfoot",
        "th", "thead", "title", "tr", "track", "ul", "script", "pre", "style", "textarea",
    ]

    private static func startsHTMLBlock(_ line: String) -> Bool {
        let indent = line.prefix { $0 == " " }.count
        guard indent < 4 else { return false }
        let text = line.dropFirst(indent)
        guard text.hasPrefix("<") else { return false }
        if text.hasPrefix("<!--") || text.hasPrefix("<?") || text.hasPrefix("<!") { return true }
        let name = text.dropFirst().drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber || $0 == "-" }.lowercased()
        if blockTags.contains(name) { return true }
        // Any other tag only starts a block when it's alone on its line.
        return text.trimmingCharacters(in: .whitespaces).wholeMatch(of: inlineTag) != nil
    }
}

extension AttributedString {
    /// Without the leading and trailing whitespace and newlines.
    func trimmed() -> AttributedString {
        var result = self
        while let first = result.characters.first, first.isWhitespace { result.characters.removeFirst() }
        while let last = result.characters.last, last.isWhitespace { result.characters.removeLast() }
        return result
    }
}
