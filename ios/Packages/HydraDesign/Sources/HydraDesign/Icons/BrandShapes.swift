import SwiftUI

/// A parsed SVG path drawn into any rect, keeping its viewport's aspect ratio and centring it
/// (like an `<img>` of the SVG). Fill it like any shape: `.fill()` uses the foreground style.
public struct SVGShape: Shape {
    public let path: Path
    public let viewport: CGSize

    public init(path: Path, viewport: CGSize) {
        self.path = path
        self.viewport = viewport
    }

    public func path(in rect: CGRect) -> Path {
        guard viewport.width > 0, viewport.height > 0 else { return Path() }
        let scale = min(rect.width / viewport.width, rect.height / viewport.height)
        let dx = rect.minX + (rect.width - viewport.width * scale) / 2
        let dy = rect.minY + (rect.height - viewport.height * scale) / 2
        return path.applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: dx, ty: dy))
    }

    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        // Keep the glyph's own ratio when only one side is proposed.
        switch (proposal.width, proposal.height) {
        case let (width?, nil): CGSize(width: width, height: width * viewport.height / viewport.width)
        case let (nil, height?): CGSize(width: height * viewport.width / viewport.height, height: height)
        case let (width?, height?): CGSize(width: width, height: height)
        case (nil, nil): viewport
        }
    }
}

/// The Hydra mark (55×49). `part` draws a single sub-path, 0…10 in file order, for the splash's
/// trace animation; nil draws the whole mark.
public struct HydraLogoShape: Shape {
    public static let viewport = CGSize(width: 55, height: 49)
    public static let partCount = HydraIconPaths.logoParts.count

    private static let whole = (try? SVGPath.path(HydraIconPaths.logo)) ?? Path()
    private static let parts = HydraIconPaths.logoParts.map { (try? SVGPath.path($0)) ?? Path() }

    public let part: Int?

    public init(part: Int? = nil) {
        self.part = part
    }

    public func path(in rect: CGRect) -> Path {
        let path = part.flatMap { Self.parts.indices.contains($0) ? Self.parts[$0] : nil } ?? Self.whole
        return SVGShape(path: path, viewport: Self.viewport).path(in: rect)
    }

    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        SVGShape(path: Path(), viewport: Self.viewport).sizeThatFits(proposal)
    }
}

public struct HydraCreatureShape: Shape {
    public static let viewport = CGSize(width: 266, height: 247)
    static let drawingOffset = CGPoint(x: 1, y: 2)
    private static let path = ((try? SVGPath.path(HydraIconPaths.creature)) ?? Path())
        .offsetBy(dx: drawingOffset.x, dy: drawingOffset.y)

    public init() {}

    public func path(in rect: CGRect) -> Path {
        SVGShape(path: Self.path, viewport: Self.viewport).path(in: rect)
    }
}

/// Steam's logo (24×24), for games imported from a linked Steam library.
public struct SteamLogoShape: Shape {
    public static let viewport = CGSize(width: 24, height: 24)
    private static let path = (try? SVGPath.path(HydraIconPaths.steam)) ?? Path()

    public init() {}

    public func path(in rect: CGRect) -> Path {
        SVGShape(path: Self.path, viewport: Self.viewport).path(in: rect)
    }
}

/// Epic Games' shield with "EPIC" cut out (32×32), for games imported from a linked Epic library.
public struct EpicShieldShape: Shape {
    public static let viewport = CGSize(width: 32, height: 32)
    private static let path = (try? SVGPath.path(HydraIconPaths.epicShield)) ?? Path()

    public init() {}

    public func path(in rect: CGRect) -> Path {
        SVGShape(path: Self.path, viewport: Self.viewport).path(in: rect)
    }
}

/// The full Epic Games logo (32×32), for playtime breakdowns.
public struct EpicLogoShape: Shape {
    public static let viewport = CGSize(width: 32, height: 32)
    private static let path = (try? SVGPath.path(HydraIconPaths.epicLogo)) ?? Path()

    public init() {}

    public func path(in rect: CGRect) -> Path {
        SVGShape(path: Self.path, viewport: Self.viewport).path(in: rect)
    }
}

#Preview("Brand glyphs") {
    HStack(spacing: 24) {
        HydraLogoShape().frame(width: 55, height: 49)
        HydraCreatureShape().frame(width: 55, height: 51)
        SteamLogoShape().frame(width: 32, height: 32)
        EpicShieldShape().frame(width: 32, height: 32)
        EpicLogoShape().frame(width: 32, height: 32)
    }
    .foregroundStyle(HydraColors.muted)
    .hydraPreviewBackground()
}
