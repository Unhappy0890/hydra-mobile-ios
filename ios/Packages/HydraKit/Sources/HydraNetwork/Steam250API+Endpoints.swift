import Foundation

extension Steam250API {
    /// The HTML of one steam250 list, such as `top250`.
    public func list(list: String) async throws -> String {
        try await client.text(HTTPRequest(.get, list.pathSegment, baseURL: baseURL))
    }
}

/// App ids linked from a steam250 list page, in page order without repeats.
public func steam250AppIds(_ html: String) -> [String] {
    let pattern = #"<a\s[^>]*data-title=[^>]*href=["']?[^\s>"']*/app/(\d+)"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let range = NSRange(html.startIndex..., in: html)
    var seen = Set<String>()
    var ids: [String] = []
    for match in regex.matches(in: html, range: range) {
        guard let idRange = Range(match.range(at: 1), in: html) else { continue }
        let id = String(html[idRange])
        if seen.insert(id).inserted { ids.append(id) }
    }
    return ids
}
