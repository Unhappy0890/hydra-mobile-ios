import SwiftUI
import HydraDesign
import HydraModel
import HydraData

// Android's LeaderboardUi.kt: ranking rows, medals and value formatting.

/// The podium's colours: seven stops top to bottom, drawn as a vertical gradient.
public enum RankMedal: String, Sendable, CaseIterable {
    case gold, silver, bronze

    public var stops: [Color] {
        switch self {
        case .gold: [0xE8AD15, 0xD5900F, 0xECBE1A, 0xB3790D, 0x66470A, 0xA37A13, 0x3E2D08].map { Color(hex: $0) }
        case .silver: [0xE3E3E3, 0xCDCDCD, 0xEEEEEE, 0xA7A7A7, 0x626262, 0xAFAFAF, 0x363636].map { Color(hex: $0) }
        case .bronze: [0xE86615, 0xD5790F, 0xEC831A, 0xB33F0D, 0x662A0A, 0xA33E13, 0x3E1408].map { Color(hex: $0) }
        }
    }

    public var brush: LinearGradient {
        LinearGradient(colors: stops, startPoint: .top, endPoint: .bottom)
    }

    /// The medal for a podium rank; nil from fourth place on.
    public static func of(_ rank: Int) -> RankMedal? {
        switch rank {
        case 1: .gold
        case 2: .silver
        case 3: .bronze
        default: nil
        }
    }
}

/// The rank number's ink on a medal.
public let medalInk = Color(hex: 0x000000, opacity: 230.0 / 255)

private enum LeaderboardStyle {
    static let rowSurface = Color(hex: 0x121212)
    static let rowTinted = Color(hex: 0xFFFFFF, opacity: 8.0 / 255)
    static let viewerSurface = Color(hex: 0x222222)
    static let rowBorder = Color(hex: 0xFFFFFF, opacity: 10.0 / 255)
    static let gapDot = Color(hex: 0xF0F1F7, opacity: 77.0 / 255)
    static var bannerScrim: LinearGradient {
        LinearGradient(
            colors: [Color(hex: 0x0D0D0D, opacity: 240.0 / 255), Color(hex: 0x0D0D0D, opacity: 184.0 / 255), Color(hex: 0x0D0D0D, opacity: 102.0 / 255)],
            startPoint: .leading, endPoint: .trailing
        )
    }
}

/// A leaderboard value as the row shows it: playtime in minutes under two hours, then hours (one
/// decimal under ten); days; or a count. Numbers group and round as Android's `NumberFormat`
/// does (half even) in `locale`, by default the device's language as `NumberFormat`'s default
/// locale is on Android ("2,5 h" on a Portuguese phone), not the app's English.
public func leaderboardValue(_ kind: LeaderboardValueKind, _ value: Double, locale: Locale = DeviceLocale.current) -> String {
    switch kind {
    case .duration:
        let minutes = value / 60
        if minutes < 120 {
            let amount = value > 0 ? max(JavaFormat.roundToInt(minutes), 1) : 0
            return String(localized: "\(String(amount)) min", bundle: #bundle)
        }
        let hours = value / 3600
        let format = NumberFormatter()
        format.locale = locale
        format.numberStyle = .decimal
        format.roundingMode = .halfEven
        format.maximumFractionDigits = hours < 10 ? 1 : 0
        return String(localized: "\(format.string(from: NSNumber(value: hours)) ?? String(hours)) h", bundle: #bundle)
    case .days:
        let days = JavaFormat.roundToInt(value)
        return String(localized: "\(days) days", bundle: #bundle)
    case .count:
        let format = NumberFormatter()
        format.locale = locale
        format.numberStyle = .decimal
        format.maximumFractionDigits = 0
        let count = Int64(JavaFormat.roundToInt(value))
        return format.string(from: NSNumber(value: count)) ?? String(count)
    }
}

/// One leaderboard place: rank strip (a medal on the podium), avatar, name, an optional
/// subtitle, and the value. The viewer's own row is lighter and says "You".
public struct LeaderboardRow: View {
    private let entry: LeaderboardEntry
    private let value: String
    private let isViewer: Bool
    private let onClick: @MainActor () -> Void
    private let medal: Bool
    private let tinted: Bool
    private let subtitle: String?

    public init(
        entry: LeaderboardEntry,
        value: String,
        isViewer: Bool,
        onClick: @escaping @MainActor () -> Void,
        medal: Bool = false,
        tinted: Bool = false,
        subtitle: String? = nil
    ) {
        self.entry = entry
        self.value = value
        self.isViewer = isViewer
        self.onClick = onClick
        self.medal = medal
        self.tinted = tinted
        self.subtitle = subtitle
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous)
        let surface = isViewer ? LeaderboardStyle.viewerSurface : tinted ? LeaderboardStyle.rowTinted : LeaderboardStyle.rowSurface
        Button(action: onClick) {
            HStack(spacing: 12) {
                RankStrip(rank: entry.rank, medal: medal ? RankMedal.of(entry.rank) : nil)
                UserAvatar(user: entry.user.toSummary(), size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(entry.user.displayName)
                            .font(HydraFont.body.weight(.bold))
                            .foregroundStyle(HydraColors.muted)
                            .lineLimit(1)
                        if isViewer { YouChip() }
                    }
                    if let subtitle {
                        HStack(spacing: 4) {
                            HydraIconImage(.trendingUp).font(.system(size: 11, weight: .semibold))
                            Text(subtitle).font(HydraFont.labelSmall).lineLimit(1)
                        }
                        .foregroundStyle(HydraColors.body)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(value)
                    .font(HydraFont.body.weight(.bold))
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
                    .frame(minWidth: 56, alignment: .trailing)
            }
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background { BannerBackground(entry.user.bannerUrl, scrim: LeaderboardStyle.bannerScrim) }
            .background(surface)
            .clipShape(shape)
            .overlay(shape.strokeBorder(tinted ? HydraColors.divider : LeaderboardStyle.rowBorder, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(LeaderboardRowButtonStyle())
        .accessibilityElement(children: .combine)
    }
}

private struct LeaderboardRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous).fill(HydraColors.indicator)
                }
            }
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The rank column: 40 pt wide, filled with the medal on the podium.
private struct RankStrip: View {
    let rank: Int
    let medal: RankMedal?

    var body: some View {
        Text(verbatim: "\(rank)")
            .font(.system(size: medal != nil ? 16 : 13, weight: medal != nil ? .bold : .medium))
            .foregroundStyle(medal != nil ? medalInk : HydraColors.body)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(width: 40)
            .frame(maxHeight: .infinity)
            .background { if let medal { medal.brush } }
    }
}

/// White "You" capsule beside the viewer's own name.
public struct YouChip: View {
    private let contentPadding: EdgeInsets

    public init(contentPadding: EdgeInsets = EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8)) {
        self.contentPadding = contentPadding
    }

    public var body: some View {
        Text("You", bundle: #bundle)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.black)
            .padding(contentPadding)
            .frame(minHeight: 16)
            .background(.white, in: .capsule)
    }
}

/// Three dots between the podium and the viewer's place further down.
public struct RankGapMarker: View {
    public init() {}

    public var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { _ in
                Circle().fill(LeaderboardStyle.gapDot).frame(width: 3, height: 3)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}

#Preview("Leaderboard") {
    let users = FakeData.users.map { LeaderboardUser(id: $0.id, displayName: $0.displayName, avatarUrl: $0.avatarUrl, bannerUrl: nil) }
    VStack(spacing: 6) {
        ForEach(Array(users.prefix(3).enumerated()), id: \.offset) { index, user in
            LeaderboardRow(
                entry: LeaderboardEntry(rank: index + 1, value: Double(90_000 - index * 20_000), user: user),
                value: leaderboardValue(.duration, Double(90_000 - index * 20_000)),
                isViewer: false, onClick: {}, medal: true, tinted: true,
                subtitle: index == 0 ? "Up 2 places" : nil
            )
        }
        RankGapMarker()
        LeaderboardRow(
            entry: LeaderboardEntry(rank: 42, value: 3_400, user: users[3]),
            value: leaderboardValue(.count, 3_400), isViewer: true, onClick: {}
        )
    }
    .hydraUIPreview()
}
