import Foundation
import Testing

@Suite struct StringCatalogTests {
    private struct Catalog: Decodable { let strings: [String: Entry] }
    private struct Entry: Decodable { let localizations: [String: Localization]? }
    private struct Localization: Decodable {
        let stringUnit: Unit?
        let variations: Variations?
        let substitutions: [String: Substitution]?
    }
    private struct Substitution: Decodable { let variations: Variations? }
    private struct Variations: Decodable { let plural: [String: Unit]? }
    private struct Unit: Decodable {}

    private static let translations = ["pt-BR", "ru", "es"]

    private static var catalogs: [URL] {
        let ios = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let files = FileManager.default.enumerator(at: ios, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        return files.filter { $0.pathExtension == "xcstrings" && !$0.path.contains("/.build/") }
    }

    @Test func everyTargetThatShowsTextHasACatalog() {
        #expect(Self.catalogs.count >= 19)
    }

    @Test(arguments: catalogs)
    func everyKeyIsTranslated(catalog url: URL) throws {
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
        for (key, entry) in catalog.strings {
            let localizations = entry.localizations ?? [:]
            for language in Self.translations {
                let localization = localizations[language]
                #expect(
                    localization?.stringUnit != nil || localization?.variations != nil,
                    "\(url.lastPathComponent) in \(url.deletingLastPathComponent().lastPathComponent): \(key) has no \(language)"
                )
            }
            let russian = localizations["ru"]
            let plurals = [russian?.variations?.plural] + (russian?.substitutions ?? [:]).values.map { $0.variations?.plural }
            for plural in plurals.compactMap({ $0 }) {
                #expect(Set(plural.keys).isSuperset(of: ["one", "few", "many", "other"]), "\(key) needs one, few, many and other in ru")
            }
        }
    }
}
