import SwiftUI

/// Hydra's avatar: a square with 4 pt corners (desktop components/avatar), never a circle on
/// content. Falls back to a monogram tile when there's no image or it can't load (offline).
/// Inside a round glass toolbar button, pass `cornerRadius: size / 2` so it sits in the circle.
public struct Avatar: View {
    private let name: String
    private let background: Color
    private let size: CGFloat
    private let imageURL: String?
    private let cornerRadius: CGFloat

    public init(name: String, background: Color, size: CGFloat = 40, imageURL: String? = nil, cornerRadius: CGFloat = HydraRadius.extraSmall) {
        self.name = name
        self.background = background
        self.size = size
        self.imageURL = imageURL
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        RemoteImage(imageURL, fadeIn: false) {
            background
        } failure: {
            monogram
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var monogram: some View {
        // Glyph sized to the tile, which is fixed: it scales with the avatar, not the text size.
        Text(Self.monogram(for: name))
            .font(.system(size: size * 0.4, weight: .bold))
            .foregroundStyle(ColorMath.content(on: background))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(background)
    }

    /// The first character of `name`, uppercased, or "?".
    public static func monogram(for name: String) -> String {
        name.first.map { String($0).uppercased() } ?? "?"
    }
}

/// The desktop friends window's presence dot: 12 pt, a 2 pt ring in the surface colour.
public struct PresenceOrb: View {
    private let online: Bool
    private let size: CGFloat
    private let ringColor: Color

    public init(online: Bool, size: CGFloat = 12, ringColor: Color = HydraColors.background) {
        self.online = online
        self.size = size
        self.ringColor = ringColor
    }

    public var body: some View {
        Circle()
            .fill(online ? HydraColors.success : HydraColors.offline)
            .padding(2)
            .background(ringColor, in: Circle())
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension View {
    /// Android's `WithPresence`: a `PresenceOrb` on the bottom-trailing corner. Nil draws none.
    public func withPresence(_ online: Bool?, orbSize: CGFloat = 12, ringColor: Color = HydraColors.background) -> some View {
        overlay(alignment: .bottomTrailing) {
            if let online {
                PresenceOrb(online: online, size: orbSize, ringColor: ringColor)
                    .offset(x: 3, y: 3)
            }
        }
    }
}

#Preview("Avatar") {
    HStack(spacing: 16) {
        Avatar(name: "marrow", background: Color(hex: 0x8A4B2A)).withPresence(true)
        Avatar(name: "Rafael", background: HydraColors.brandBlue, size: 56).withPresence(false)
        Avatar(name: "light", background: Color(hex: 0xE9E2C8), size: 56)
        Avatar(name: "", background: HydraColors.surfaceHigh, size: 36, cornerRadius: 18)
    }
    .hydraPreviewBackground()
}
