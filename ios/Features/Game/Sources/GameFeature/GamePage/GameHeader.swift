import SwiftUI
import HydraData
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
                        Label(String(localized: "Add to library", bundle: #bundle), hydraIcon: .plus)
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
            Text("\(formatCompact(stats.activePlayers)) playing", bundle: #bundle)
            if let rating = stats.rating {
                HydraIconImage(.star, size: 14)
                    .padding(.leading, 6)
                    .accessibilityHidden(true)
                Text("\(formatRating(rating)) rating", bundle: #bundle)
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
                    Text(played ? String(localized: "Played for \(formatPlaytime(playtimeMinutes))", bundle: #bundle) : String(localized: "You haven't played this yet", bundle: #bundle))
                        .font(HydraFont.body)
                        .foregroundStyle(HydraColors.body)
                        .lineLimit(1)
                    if manualPlaytime && played { ManualPlaytimePill() }
                }
                if played, let lastPlayedAt {
                    Text(lastPlayedText(lastPlayedAt))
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
        Text("Set manually", bundle: #bundle)
            .font(.caption2.weight(.medium))
            .foregroundStyle(HydraColors.secondary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .frame(minHeight: height)
            .background(Color(hex: 0x1F1F1F), in: .capsule)
            .overlay(Capsule().strokeBorder(Color(hex: 0x333333), lineWidth: 1))
    }
}

func lastPlayedText(
    _ epochMillis: Int64,
    now: Int64 = currentEpochMillis(),
    timeZone: TimeZone = .current,
    locale: Locale = DeviceLocale.current
) -> String {
    let day = formatRelativeTime(epochMillis, now: now, resolution: RelativeTime.day, inSentence: true, timeZone: timeZone, locale: locale)
    return String(localized: "Last played \(day)", bundle: #bundle)
}
