import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// The text title when there's no logo, then the byline, stats and one line: "Add to library", or
/// your playtime once the game is in the library. Both are as tall, so adding the game moves
/// nothing.
struct GameTitle: View {
    let game: Game
    let showTitle: Bool
    let inLibrary: Bool
    let accent: AccentColors
    let onAddToLibrary: @MainActor () -> Void
    var playtimeMinutes = 0
    var lastPlayedAt: Int64?
    var manualPlaytime = false
    var stats: GameStats?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if showTitle {
                Text(game.title)
                    .font(HydraFont.titleLarge)
                    .foregroundStyle(HydraColors.muted)
                    .accessibilityAddTraits(.isHeader)
            }
            if !game.byline.isEmpty {
                Text(game.byline)
                    .font(.caption)
                    .foregroundStyle(HydraColors.secondary)
                    .lineLimit(1)
            }
            if let stats { StatsLine(stats: stats) }
            ZStack(alignment: .leading) {
                if inLibrary {
                    PlaytimeLine(playtimeMinutes: playtimeMinutes, lastPlayedAt: lastPlayedAt, manualPlaytime: manualPlaytime)
                        .frame(maxWidth: .infinity, minHeight: GameLayout.libraryLineHeight, alignment: .leading)
                        .transition(.opacity)
                } else {
                    Button(action: onAddToLibrary) {
                        // The accent picked its ink by contrast; the button's own rule (luminance)
                        // can disagree on mid tones.
                        Label("Add to library", hydraIcon: .plus)
                            .foregroundStyle(accent.content)
                    }
                    .hydraButton(.primary(accent: accent.container))
                    .frame(minHeight: GameLayout.libraryLineHeight)
                    .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: inLibrary)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StatsLine: View {
    let stats: GameStats

    var body: some View {
        HStack(spacing: 6) {
            HydraIconImage(.players, size: 14).accessibilityHidden(true)
            Text("\(formatCompact(stats.activePlayers)) playing")
            if let rating = stats.rating {
                HydraIconImage(.star, size: 14)
                    .padding(.leading, 6)
                    .accessibilityHidden(true)
                Text("\(formatRating(rating)) rating")
            }
        }
        .font(.caption)
        .foregroundStyle(HydraColors.secondary)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

private struct PlaytimeLine: View {
    let playtimeMinutes: Int
    let lastPlayedAt: Int64?
    let manualPlaytime: Bool

    var body: some View {
        let played = playtimeMinutes > 0
        HStack(spacing: 6) {
            HydraIconImage(.clock, size: 14)
                .foregroundStyle(HydraColors.body)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text(played ? "Played for \(formatPlaytime(playtimeMinutes))" : "You haven't played this yet")
                        .font(HydraFont.body)
                        .foregroundStyle(HydraColors.body)
                        .lineLimit(1)
                    if manualPlaytime && played { ManualPlaytimePill() }
                }
                if played, let lastPlayedAt {
                    Text("Last played \(lastPlayedDay(lastPlayedAt))")
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                        .lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ManualPlaytimePill: View {
    @ScaledMetric private var height: CGFloat = 22

    var body: some View {
        Text("Set manually")
            .font(.caption2.weight(.medium))
            .foregroundStyle(HydraColors.secondary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(minHeight: height)
            .background(Color(hex: 0x1F1F1F), in: .capsule)
            .overlay(Capsule().strokeBorder(Color(hex: 0x333333), lineWidth: 1))
    }
}

/// Android's `DateUtils.getRelativeTimeSpanString(time, now, DAY_IN_MILLIS)`: "Today",
/// "Yesterday", "3 days ago" within a week (calendar days; "Tomorrow", "In 3 days" for a clock
/// ahead of ours), then the date with its year (`FORMAT_SHOW_YEAR` is in that overload's flags).
func lastPlayedDay(
    _ epochMillis: Int64,
    now: Int64 = currentEpochMillis(),
    calendar: Calendar = .current,
    locale: Locale = .current
) -> String {
    let week: Int64 = 7 * 24 * 60 * 60 * 1000
    if abs(now - epochMillis) < week {
        let from = calendar.startOfDay(for: Date(epochMillis: epochMillis))
        let to = calendar.startOfDay(for: Date(epochMillis: now))
        let days = calendar.dateComponents([.day], from: from, to: to).day ?? 0
        switch days {
        case 0: return "Today"
        case 1: return "Yesterday"
        case -1: return "Tomorrow"
        case ..<0: return "In \(-days) days"
        default: return "\(days) days ago"
        }
    }
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.setLocalizedDateFormatFromTemplate("yMMMd")
    return formatter.string(from: Date(epochMillis: epochMillis))
}
