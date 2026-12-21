import SwiftUI

/// Android's `HydraIcons` (Lucide strokes on a 24 dp grid) mapped to SF Symbols, so icons follow
/// the text's size, weight and Dynamic Type like the rest of iOS. The few glyphs SF Symbols has
/// no match for (the Hydra mark, store logos, cloud-off) are drawn from the Android path data.
///
/// Use `Image(systemName: icon.systemName!)` or `Label(_:systemImage:)` where an API wants a
/// symbol name, and `HydraIconImage(icon)` / `Label(_:hydraIcon:)` where the icon may be custom.
public enum HydraIcon: String, CaseIterable, Sendable {
    case home, library, friends, settings, search, sync, folder, folderFilled
    /// Library "All" category.
    case layers
    case monitor, smartphone
    /// Steam's logo, for games imported from a linked Steam library.
    case steamLibrary
    /// Epic's shield, for games imported from a linked Epic library.
    case epicLibrary
    case epicLogo
    case gamepad, pin, alertTriangle, palette, image
    /// Library compact view.
    case square
    /// Library large view.
    case rows
    case chevronDown, chevronUp, chevronRight, chevronLeft
    case arrowBack, arrowDown, arrowUpLeft, sort
    /// Sort & filter.
    case sliders
    case grid, listView, clock, trophy, cloud, mail, key, gift, zzz, cloudOff, flame, trendingUp
    /// Overflow menu. iOS draws it horizontally ("…"), as the design canvas does.
    case moreVertical
    /// Drag handle; iOS's reorder grip.
    case gripVertical
    case userPlus, userMinus, user, copy, clipboard, share, heart, heartFilled, plus, close, check
    case checkCircle, externalLink, trash, ban, flag, wifiOff, globe, lock, logIn, logOut, eyeOff, eye
    case bell, shuffle, info, history, pencil, download, players
    /// Desktop's "Show original".
    case languages
    case reply, star, starFilled, thumbsUp, thumbsUpFilled, thumbsDown, thumbsDownFilled, message
    case maximize, play, smile, keyboard
    /// "More reactions".
    case smilePlus
    case send, alertCircle, unlock, award
    /// The Hydra mark.
    case hydraLogo

    /// The SF Symbol for this icon, or nil for a custom glyph (see `glyph`).
    public var systemName: String? {
        switch self {
        case .home: "house"
        case .library: "square.stack"
        case .friends: "person.2"
        case .settings: "gearshape"
        case .search: "magnifyingglass"
        case .sync: "arrow.triangle.2.circlepath"
        case .folder: "folder"
        case .folderFilled: "folder.fill"
        case .layers: "square.3.layers.3d"
        case .monitor: "display"
        case .smartphone: "iphone"
        case .steamLibrary, .epicLibrary, .epicLogo, .hydraLogo, .cloudOff: nil
        case .gamepad: "gamecontroller"
        case .pin: "pin"
        case .alertTriangle: "exclamationmark.triangle"
        case .palette: "paintpalette"
        case .image: "photo"
        case .square: "square"
        case .rows: "rectangle.split.1x2"
        case .chevronDown: "chevron.down"
        case .chevronUp: "chevron.up"
        case .chevronRight: "chevron.right"
        case .chevronLeft: "chevron.left"
        case .arrowBack: "arrow.left"
        case .arrowDown: "arrow.down"
        case .arrowUpLeft: "arrow.up.left"
        case .sort: "arrow.up.arrow.down"
        case .sliders: "slider.horizontal.3"
        case .grid: "square.grid.2x2"
        case .listView: "list.bullet"
        case .clock: "clock"
        case .trophy: "trophy"
        case .cloud: "cloud"
        case .mail: "envelope"
        case .key: "key"
        case .gift: "gift"
        case .zzz: "zzz"
        case .flame: "flame"
        case .trendingUp: "chart.line.uptrend.xyaxis"
        case .moreVertical: "ellipsis"
        case .gripVertical: "line.3.horizontal"
        case .userPlus: "person.badge.plus"
        case .userMinus: "person.badge.minus"
        case .user: "person"
        case .copy: "doc.on.doc"
        case .clipboard: "doc.on.clipboard"
        case .share: "square.and.arrow.up"
        case .heart: "heart"
        case .heartFilled: "heart.fill"
        case .plus: "plus"
        case .close: "xmark"
        case .check: "checkmark"
        case .checkCircle: "checkmark.circle"
        case .externalLink: "arrow.up.right.square"
        case .trash: "trash"
        case .ban: "nosign"
        case .flag: "flag"
        case .wifiOff: "wifi.slash"
        case .globe: "globe"
        case .lock: "lock"
        case .logIn: "arrow.right.circle"
        case .logOut: "rectangle.portrait.and.arrow.right"
        case .eyeOff: "eye.slash"
        case .eye: "eye"
        case .bell: "bell"
        case .shuffle: "shuffle"
        case .info: "info.circle"
        case .history: "clock.arrow.circlepath"
        case .pencil: "pencil"
        case .download: "arrow.down.to.line"
        case .players: "person.3"
        case .languages: "translate"
        case .reply: "arrowshape.turn.up.left"
        case .star: "star"
        case .starFilled: "star.fill"
        case .thumbsUp: "hand.thumbsup"
        case .thumbsUpFilled: "hand.thumbsup.fill"
        case .thumbsDown: "hand.thumbsdown"
        case .thumbsDownFilled: "hand.thumbsdown.fill"
        case .message: "bubble.left"
        case .maximize: "arrow.up.left.and.arrow.down.right"
        case .play: "play.fill"
        case .smile: "face.smiling"
        case .keyboard: "keyboard"
        case .smilePlus: "face.dashed"
        case .send: "paperplane"
        case .alertCircle: "exclamationmark.circle"
        case .unlock: "lock.open"
        case .award: "rosette"
        }
    }

    /// How a custom icon is drawn, for the icons with no SF Symbol.
    public var glyph: HydraGlyph? {
        switch self {
        case .hydraLogo: .filled(HydraIconPaths.logo, viewport: HydraLogoShape.viewport)
        case .steamLibrary: .filled(HydraIconPaths.steam, viewport: SteamLogoShape.viewport)
        case .epicLibrary: .filled(HydraIconPaths.epicShield, viewport: EpicShieldShape.viewport)
        case .epicLogo: .filled(HydraIconPaths.epicLogo, viewport: EpicLogoShape.viewport)
        // Lucide's cloud-off: SF Symbols only has a slashed iCloud, which is reserved for Apple's iCloud.
        case .cloudOff: .stroked(
            "m2 2 20 20 M5.782 5.782A7 7 0 0 0 9 19h8.5a4.5 4.5 0 0 0 1.307-.193 " +
                "M21.532 16.5A4.5 4.5 0 0 0 17.5 8h-1.79A7.008 7.008 0 0 0 10 5.07"
        )
        default: nil
        }
    }
}

/// A custom icon drawn from SVG path data.
public enum HydraGlyph: Sendable, Equatable {
    /// Filled with the foreground style, keeping `viewport`'s aspect ratio.
    case filled(String, viewport: CGSize)
    /// A Lucide stroke on the 24 grid: 2 units wide, round caps and joins.
    case stroked(String)
}

/// Draws a `HydraIcon` `size` points wide at the default text size (20, a body-text symbol's
/// footprint), scaled with Dynamic Type relative to `textStyle`: its SF Symbol, or its custom glyph
/// in a square. Colour it with `.foregroundStyle`.
///
/// A font set around it (`.font(.caption2)`) sizes the SF Symbol instead, as for any symbol. With
/// none, the symbol gets a font of its own from `size`: one left to the default font is sized by
/// the system text size alone, so inside a `List` row it ignored `.dynamicTypeSize`.
public struct HydraIconImage: View {
    private let icon: HydraIcon
    @ScaledMetric private var glyphSize: CGFloat
    @Environment(\.font) private var font

    public init(_ icon: HydraIcon, size: CGFloat = 20, relativeTo textStyle: Font.TextStyle = .body) {
        self.icon = icon
        _glyphSize = ScaledMetric(wrappedValue: size, relativeTo: textStyle)
    }

    public var body: some View {
        if let name = icon.systemName {
            Image(systemName: name)
                .font(Self.symbolFont(around: font, glyphSize: glyphSize))
        } else if let glyph = icon.glyph {
            GlyphView(glyph: glyph)
                .frame(width: glyphSize, height: glyphSize)
                .accessibilityHidden(true)
        }
    }

    /// The font around the icon, else one that draws the symbol `glyphSize` wide: a 17 pt (body)
    /// symbol covers about 20 pt.
    nonisolated static func symbolFont(around font: Font?, glyphSize: CGFloat) -> Font {
        font ?? .system(size: glyphSize * 17 / 20)
    }
}

private struct GlyphView: View {
    let glyph: HydraGlyph

    var body: some View {
        switch glyph {
        case let .filled(data, viewport):
            SVGShape(path: GlyphCache.path(data), viewport: viewport)
        case let .stroked(data):
            StrokedGlyphShape(path: GlyphCache.path(data))
        }
    }
}

/// A Lucide stroke whose width scales with the drawn size, like the 24-unit vector it came from.
private struct StrokedGlyphShape: Shape {
    let path: Path

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let scaled = SVGShape(path: path, viewport: CGSize(width: 24, height: 24)).path(in: rect)
        return scaled.strokedPath(StrokeStyle(lineWidth: 2 * scale, lineCap: .round, lineJoin: .round))
    }
}

private enum GlyphCache {
    static func path(_ data: String) -> Path {
        switch data {
        case HydraIconPaths.logo: logo
        case HydraIconPaths.steam: steam
        case HydraIconPaths.epicShield: epicShield
        case HydraIconPaths.epicLogo: epicLogo
        default: (try? SVGPath.path(data)) ?? Path()
        }
    }

    static let logo = (try? SVGPath.path(HydraIconPaths.logo)) ?? Path()
    static let steam = (try? SVGPath.path(HydraIconPaths.steam)) ?? Path()
    static let epicShield = (try? SVGPath.path(HydraIconPaths.epicShield)) ?? Path()
    static let epicLogo = (try? SVGPath.path(HydraIconPaths.epicLogo)) ?? Path()
}

extension Label where Title == Text, Icon == HydraIconImage {
    /// A label whose icon may be a custom Hydra glyph.
    @MainActor public init(_ title: String, hydraIcon: HydraIcon) {
        self.init { Text(title) } icon: { HydraIconImage(hydraIcon) }
    }
}

#Preview("Icons") {
    ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 12)], spacing: 16) {
            ForEach(HydraIcon.allCases, id: \.self) { icon in
                VStack(spacing: 6) {
                    HydraIconImage(icon).font(.title3)
                    Text(icon.rawValue).font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding()
    }
    .foregroundStyle(HydraColors.muted)
    .hydraPreviewBackground()
}
