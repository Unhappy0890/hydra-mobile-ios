import Foundation
import HydraModel
import HydraNetwork

// Port of Android's `GameRegions.kt`: which regions a classic's SKUs belong to, and the system
// requirements of a Steam game.

private let sonyPrefixes: [(GameRegion, Set<String>)] = [
    (.usa, ["SCUS", "SLUS", "SCUD", "SLUD", "BCUS", "BLUS", "BCUD", "NPUA", "NPUB"]),
    (.europe, ["SCES", "SLES", "SCED", "SLED", "BCES", "BLES", "BCED", "NPEA", "NPEB"]),
    (.japan, ["SCPS", "SLPS", "SLPM", "SIPS", "PAPX", "PCPX", "SRPM", "BCJS", "BLJS", "BLJM", "NPJA", "NPJB", "NPJD"]),
    (.korea, ["SCKA", "SLKA", "BCKS", "BLKS", "BCKD"]),
    (.asia, ["BCAS", "BLAS", "NPHA", "NPHB"]),
]


private let dolphinPlatforms = ["gamecube", "wii"]

private func regionOf(sku: String, dolphin: Bool) -> GameRegion? {
    let code = sku.trimmed.uppercased()
    let prefix = String(code.prefix(4))
    if let match = sonyPrefixes.first(where: { $0.1.contains(prefix) }) { return match.0 }
    if let match = code.wholeMatch(of: /(?:UL|UC|NP)([A-Z])[A-Z][-_ .]?[0-9]{5}/) {
        switch match.output.1 {
        case "U": return .usa
        case "E": return .europe
        case "J": return .japan
        case "K": return .korea
        case "A", "H": return .asia
        default: return nil
        }
    }
    if dolphin, code.wholeMatch(of: /[A-Z0-9]{6}/) != nil {
        let letter = code[code.index(code.startIndex, offsetBy: 3)]
        switch letter {
        case "B", "E", "N": return .usa
        case "D", "F", "H", "I", "L", "M", "P", "R", "S", "U", "V", "X", "Y", "Z": return .europe
        case "J": return .japan
        case "K", "Q", "T": return .korea
        case "W": return .asia
        default: return nil
        }
    }
    return nil
}

func regionsOf(skus: [String], platform: String?) -> [GameRegion] {
    let name = platform?.lowercased()
    let dolphin = name.map { name in dolphinPlatforms.contains { name.contains($0) } } == true
    let found = Set(skus.compactMap { regionOf(sku: $0, dolphin: dolphin) })
    return GameRegion.allCases.filter(found.contains)
}

extension SteamAppDetailsDTO {
    func requirements() -> SystemRequirements? {
        guard let requirements = pcRequirements?.objectValue else { return nil }
        func html(_ key: String) -> String? { requirements[key]?.content.nonBlank }
        let minimum = html("minimum")
        let recommended = html("recommended")
        if minimum == nil && recommended == nil { return nil }
        return SystemRequirements(minimumHtml: minimum, recommendedHtml: recommended)
    }
}
