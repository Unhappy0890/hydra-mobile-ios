import Foundation

extension AttributedString {
    /// Compose's `AnnotatedString.fromHtml` (Android's `Html.fromHtml`, compact mode) for the
    /// rich text Hydra stores: reviews, replies, comments, game descriptions.
    ///
    /// Bold, italic, underline, strikethrough and links carry over as inline presentation
    /// intents, so they merge with the `Text`'s own font. Blocks (`p`, `div`, headings, list
    /// items, quotes) start on a new line, `br` breaks the line, list items get a bullet, and
    /// whitespace collapses as in a browser. Entities are decoded; images and scripts dropped.
    /// Runs on any thread, unlike `NSAttributedString`'s WebKit HTML import.
    public static func fromHtml(_ html: String) -> AttributedString {
        var parser = HTMLTextParser()
        parser.parse(html)
        return parser.output
    }

    /// This text without leading and trailing whitespace (Kotlin's `trimmed()`).
    public func trimmingWhitespace() -> AttributedString {
        let characters = self.characters
        guard let first = characters.firstIndex(where: { !$0.isWhitespace }),
              let last = characters.lastIndex(where: { !$0.isWhitespace }) else { return AttributedString() }
        return AttributedString(self[first...last])
    }
}

private struct HTMLTextParser {
    private(set) var output = AttributedString()
    /// The last character written, for collapsing whitespace across runs and tags.
    private var lastCharacter: Character?

    private var bold = 0
    private var italic = 0
    private var underline = 0
    private var strikethrough = 0
    private var monospace = 0
    private var links: [URL?] = []
    private var skipping: String?

    mutating func parse(_ html: String) {
        var index = html.startIndex
        var text = ""
        while index < html.endIndex {
            let character = html[index]
            guard character == "<" else {
                text.append(character)
                index = html.index(after: index)
                continue
            }
            if html[index...].hasPrefix("<!--") {
                flush(&text)
                index = html.range(of: "-->", range: index..<html.endIndex)?.upperBound ?? html.endIndex
                continue
            }
            guard let close = html[index...].firstIndex(of: ">") else {
                text.append(contentsOf: html[index...])
                break
            }
            let body = html[html.index(after: index)..<close]
            guard let tag = Tag(body) else {
                // Not a tag ("a < b"): keep the text.
                text.append(character)
                index = html.index(after: index)
                continue
            }
            flush(&text)
            handle(tag)
            index = html.index(after: close)
        }
        flush(&text)
    }

    // MARK: Text

    private mutating func flush(_ raw: inout String) {
        defer { raw = "" }
        guard !raw.isEmpty, skipping == nil else { return }
        var collapsed = ""
        for character in decodeEntities(raw) {
            if character == " " || character == "\n" || character == "\t" || character == "\r" {
                let previous = collapsed.last ?? lastCharacter ?? "\n"
                if previous != " ", previous != "\n" { collapsed.append(" ") }
            } else {
                collapsed.append(character)
            }
        }
        append(collapsed)
    }

    private mutating func append(_ string: String) {
        guard !string.isEmpty else { return }
        var run = AttributedString(string)
        var intent: InlinePresentationIntent = []
        if bold > 0 { intent.insert(.stronglyEmphasized) }
        if italic > 0 { intent.insert(.emphasized) }
        if strikethrough > 0 { intent.insert(.strikethrough) }
        if monospace > 0 { intent.insert(.code) }
        if !intent.isEmpty { run.inlinePresentationIntent = intent }
        if underline > 0 { run.underlineStyle = .single }
        if let link = links.last(where: { $0 != nil }) ?? nil { run.link = link }
        output += run
        lastCharacter = string.last
    }

    /// Compact mode: a block starts and ends on its own line, without blank lines between.
    private mutating func newline() {
        guard let lastCharacter, lastCharacter != "\n" else { return }
        output += AttributedString("\n")
        self.lastCharacter = "\n"
    }

    // MARK: Tags

    private mutating func handle(_ tag: Tag) {
        if let skipping {
            if tag.closing, tag.name == skipping { self.skipping = nil }
            return
        }
        let delta = tag.closing ? -1 : 1
        switch tag.name {
        case "br":
            output += AttributedString("\n")
            lastCharacter = "\n"
        case "p", "div", "ul", "ol", "blockquote", "h1", "h2", "h3", "h4", "h5", "h6":
            newline()
            if tag.name.hasPrefix("h"), !tag.selfClosing { bold = max(bold + delta, 0) }
        case "li":
            newline()
            if !tag.closing { append("• ") }
        case "b", "strong":
            if !tag.selfClosing { bold = max(bold + delta, 0) }
        case "i", "em", "cite", "dfn":
            if !tag.selfClosing { italic = max(italic + delta, 0) }
        case "u", "ins":
            if !tag.selfClosing { underline = max(underline + delta, 0) }
        case "s", "strike", "del":
            if !tag.selfClosing { strikethrough = max(strikethrough + delta, 0) }
        case "tt", "code":
            if !tag.selfClosing { monospace = max(monospace + delta, 0) }
        case "a":
            if tag.closing {
                if !links.isEmpty { links.removeLast() }
            } else if !tag.selfClosing {
                links.append(tag.attribute("href").flatMap { URL(string: decodeEntities($0)) })
            }
        case "script", "style":
            if !tag.closing, !tag.selfClosing { skipping = tag.name }
        default:
            break
        }
    }

    private struct Tag {
        let name: String
        let closing: Bool
        let selfClosing: Bool
        private let attributes: Substring

        init?(_ body: Substring) {
            var rest = body
            closing = rest.first == "/"
            if closing { rest = rest.dropFirst() }
            selfClosing = rest.last == "/"
            if selfClosing { rest = rest.dropLast() }
            let nameEnd = rest.firstIndex(where: { $0.isWhitespace }) ?? rest.endIndex
            let name = rest[..<nameEnd]
            guard let first = name.first, first.isLetter, name.allSatisfy({ $0.isLetter || $0.isNumber }) else { return nil }
            self.name = name.lowercased()
            attributes = rest[nameEnd...]
        }

        func attribute(_ wanted: String) -> String? {
            var rest = attributes[...]
            while let equals = rest.firstIndex(of: "=") {
                let key = rest[..<equals].split(whereSeparator: { $0.isWhitespace }).last.map { $0.lowercased() }
                var value = rest[rest.index(after: equals)...].drop(while: { $0.isWhitespace })
                let parsed: Substring
                if let quote = value.first, quote == "\"" || quote == "'" {
                    value = value.dropFirst()
                    let end = value.firstIndex(of: quote) ?? value.endIndex
                    parsed = value[..<end]
                    rest = end < value.endIndex ? value[value.index(after: end)...] : value[end...]
                } else {
                    let end = value.firstIndex(where: { $0.isWhitespace }) ?? value.endIndex
                    parsed = value[..<end]
                    rest = value[end...]
                }
                if key == wanted { return String(parsed) }
            }
            return nil
        }
    }
}

/// Decodes `&amp;`, `&#39;`, `&#x2014;` and the named entities rich text uses; others stay as typed.
func decodeEntities(_ string: String) -> String {
    guard string.contains("&") else { return string }
    var result = ""
    var index = string.startIndex
    while index < string.endIndex {
        let character = string[index]
        guard character == "&",
              let semicolon = string[index...].prefix(12).firstIndex(of: ";") else {
            result.append(character)
            index = string.index(after: index)
            continue
        }
        let name = string[string.index(after: index)..<semicolon]
        if let decoded = decodeEntity(name) {
            result.append(decoded)
            index = string.index(after: semicolon)
        } else {
            result.append(character)
            index = string.index(after: index)
        }
    }
    return result
}

private func decodeEntity(_ name: Substring) -> Character? {
    if name.hasPrefix("#") {
        let digits = name.dropFirst()
        let value = digits.first == "x" || digits.first == "X" ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
        return value.flatMap(Unicode.Scalar.init).map(Character.init)
    }
    return namedEntities[String(name)]
}

private let namedEntities: [String: Character] = [
    "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
    "mdash": "\u{2014}", "ndash": "\u{2013}", "hellip": "\u{2026}", "bull": "\u{2022}", "middot": "\u{00B7}",
    "lsquo": "\u{2018}", "rsquo": "\u{2019}", "ldquo": "\u{201C}", "rdquo": "\u{201D}",
    "laquo": "\u{00AB}", "raquo": "\u{00BB}", "copy": "\u{00A9}", "reg": "\u{00AE}", "trade": "\u{2122}",
    "deg": "\u{00B0}", "times": "\u{00D7}", "euro": "\u{20AC}", "pound": "\u{00A3}", "yen": "\u{00A5}",
]
