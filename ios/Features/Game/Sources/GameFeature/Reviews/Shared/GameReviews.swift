import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Android's GameReviews.kt: the review summary, rate prompt, locked notice and review form shared
// by the game page and the reviews page.

/// "Reviews" title, summary card and rate prompt; a short preview of the list follows.
struct ReviewsHeader: View {
    let summary: ReviewSummary
    let onRate: (@MainActor (_ score: Int) -> Void)?
    var locked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(String(localized: "Reviews", bundle: #bundle), count: summary.count > 0 ? formatCompact(summary.count) : nil)
            VStack(alignment: .leading, spacing: 0) {
                if summary.count > 0 {
                    SummaryCard(summary: summary)
                    Spacer().frame(height: 12)
                }
                if locked {
                    ReviewLockedNotice()
                    Spacer().frame(height: 8)
                } else if let onRate {
                    RatePrompt(onRate: onRate)
                    Spacer().frame(height: 8)
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

/// Who may rate the game, whether the form is locked behind playtime, and whether to ask for a review.
struct ReviewGate: Sendable, Hashable {
    var canRate = true
    var locked = false
    var showPrompt = false
}

func reviewGateOf(
    details: GameDetails,
    signedIn: Bool,
    hasReviewed: Bool?,
    promptDismissedAt: Int64,
    now: Int64 = currentEpochMillis()
) -> ReviewGate {
    let reviewed = hasReviewed == true || details.reviews.contains { $0.isOwn }
    let enoughPlaytime = hasReviewPlaytime(details.playtimeMinutes)
    let promptQuiet = now - promptDismissedAt < ReviewRules.promptQuietMillis
    return ReviewGate(
        canRate: !reviewed && (!signedIn || enoughPlaytime),
        locked: signedIn && !reviewed && !enoughPlaytime,
        showPrompt: signedIn && details.inLibrary && enoughPlaytime && hasReviewed == false && !promptQuiet
    )
}

func hasReviewPlaytime(_ minutes: Int) -> Bool { minutes >= ReviewRules.minPlaytimeMinutes }

enum ReviewRules {
    static let minPlaytimeMinutes = 60
    static let promptQuietMillis: Int64 = 7 * 24 * 60 * 60 * 1000
}

struct ReviewLockedNotice: View {
    var body: some View {
        HydraCard(padding: 16) {
            HStack(spacing: 12) {
                HydraIconImage(.lock)
                    .font(.system(size: 18))
                    .frame(width: 20, height: 20)
                    .foregroundStyle(HydraColors.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Review locked", bundle: #bundle)
                        .font(HydraFont.titleSmall)
                        .foregroundStyle(HydraColors.muted)
                    // Android reads the plural with 1: the hour of playtime a review needs.
                    Text("Play for \(ReviewRules.minPlaytimeMinutes / 60) hours to leave a review for this game", bundle: #bundle)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// Floats over the bottom of the game page until the player answers it.
struct ReviewPromptBalloon: View {
    static let maxWidth: CGFloat = 560

    let onLater: @MainActor () -> Void
    let onYes: @MainActor () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("You seem to have enjoyed this game", bundle: #bundle)
                .font(HydraFont.titleSmall)
                .foregroundStyle(HydraColors.muted)
            Text("Would you like to leave a review?", bundle: #bundle)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .padding(.top, 2)
            HStack(spacing: 8) {
                Button(String(localized: "Maybe later", bundle: #bundle), action: onLater)
                    .hydraButton(.text, size: .regular)
                Button(action: onYes) { Text("Yes", bundle: #bundle).frame(minWidth: 72) }
                    .hydraButton(.primary, size: .regular)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 12)
        }
        .padding(.leading, 16)
        .padding([.top, .trailing, .bottom], 14)
        .frame(maxWidth: Self.maxWidth, alignment: .leading)
        .hydraGlass(in: RoundedRectangle(cornerRadius: 16, style: .continuous), interactive: false)
    }
}

/// The average, its stars and the review count, plus a bar per star score when the API sent the breakdown.
struct SummaryCard: View {
    let summary: ReviewSummary
    var framed = true

    var body: some View {
        if framed {
            HydraCard(padding: 16) { content.frame(maxWidth: .infinity, alignment: .leading) }
        } else {
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var averageText: String { summary.average.map(formatRating) ?? "—" }
    private var countText: String { reviewsCount(summary.count) }
    private var ratingDescription: String {
        summary.average.map { String(localized: "Rated \(formatRating($0)) out of 5", bundle: #bundle) + ", " + countText } ?? countText
    }

    @ViewBuilder
    private var content: some View {
        if summary.distribution.isEmpty {
            // Stats the API cached before it sent the breakdown: keep the card compact.
            HStack(spacing: 16) {
                Text(averageText).font(HydraFont.display).foregroundStyle(HydraColors.muted)
                VStack(alignment: .leading, spacing: 4) {
                    StarRow(rating: summary.average ?? 0, size: 16)
                    Text(countText).font(.caption).foregroundStyle(HydraColors.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ratingDescription)
        } else {
            let total = max(summary.distribution.values.reduce(0, +), 1)
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(averageText).font(HydraFont.display).foregroundStyle(HydraColors.muted)
                    StarRow(rating: summary.average ?? 0, size: 14)
                    Text(countText).font(.caption).foregroundStyle(HydraColors.secondary)
                }
                .frame(minWidth: 96, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ratingDescription)
                VStack(spacing: 6) {
                    ForEach([5, 4, 3, 2, 1], id: \.self) { score in
                        ScoreBar(score: score, count: summary.distribution[score] ?? 0, total: total)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

/// One star score's row: its review count, and a bar for its share of all reviews.
private struct ScoreBar: View {
    let score: Int
    let count: Int
    let total: Int

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        HStack(spacing: 6) {
            Text(verbatim: "\(score)")
                .font(HydraFont.labelMedium)
                .foregroundStyle(HydraColors.secondary)
                .frame(minWidth: 8, alignment: .trailing)
            Image(systemName: "star.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 10, height: 10)
                .foregroundStyle(HydraColors.secondary)
            // Android's track is white at 8%, the border token's value.
            shape
                .fill(HydraColors.border)
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    if count > 0 {
                        // A score with a single review among thousands still shows a sliver.
                        GeometryReader { proxy in
                            shape
                                .fill(HydraColors.muted)
                                .frame(width: max(proxy.size.width * CGFloat(count) / CGFloat(total), 3))
                        }
                    }
                }
                .padding(.leading, 2)
            Text(verbatim: "\(count)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(HydraColors.secondary)
                .frame(minWidth: 34, alignment: .trailing)
        }
        .frame(minHeight: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(scoreStars(score)), \(reviewsCount(count))")
    }
}

/// Five white stars, the one the average ends in filled to its fraction.
struct StarRow: View {
    let rating: Double
    let size: CGFloat

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { index in
                let fill = min(max(rating - Double(index - 1), 0), 1)
                ZStack {
                    star("star")
                    if fill > 0 {
                        // `.leading` flips under right-to-left, as Android's clip does.
                        star("star.fill").mask(alignment: .leading) {
                            Rectangle().frame(width: size * fill)
                        }
                    }
                }
                .frame(width: size, height: size)
            }
        }
        .foregroundStyle(HydraColors.muted)
        .accessibilityHidden(true)
    }

    private func star(_ name: String) -> some View {
        Image(systemName: name).resizable().scaledToFit().frame(width: size, height: size)
    }
}

/// "Leave a review · Tap a star to rate" with five empty stars; a tap opens the form at that score.
struct RatePrompt: View {
    let onRate: @MainActor (Int) -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Leave a review", bundle: #bundle)
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                Text("Tap a star to rate", bundle: #bundle)
                    .font(.caption)
                    .foregroundStyle(HydraColors.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ForEach(1...5, id: \.self) { score in
                Button {
                    HydraHaptics.tick()
                    onRate(score)
                } label: {
                    Image(systemName: "star")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 22, height: 22)
                        .foregroundStyle(HydraColors.disabled)
                        .frame(width: 44, height: 48)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(rateStars(score))
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
        .clipShape(shape)
    }
}

/// Review form: star picker, 1000-character body, submit. Present it with `reviewSheet`.
struct ReviewSheet: View {
    let gameTitle: String
    let draft: ReviewDraft
    let onScoreChange: @MainActor (Int) -> Void
    let onTextChange: @MainActor (String) -> Void
    let onSubmit: @MainActor () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Leave a review", bundle: #bundle)
                        .font(HydraFont.titleLarge)
                        .foregroundStyle(HydraColors.muted)
                        .accessibilityAddTraits(.isHeader)
                    Text(gameTitle)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                }
                stars
                field
                Button(action: onSubmit) { Text("Submit", bundle: #bundle).frame(maxWidth: .infinity) }
                    .hydraButton(.primary)
                    .disabled(!draft.canSubmit)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private var stars: some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(1...5, id: \.self) { score in
                    let selected = score <= draft.score
                    Button { pick(score) } label: {
                        Image(systemName: selected ? "star.fill" : "star")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 28, height: 28)
                            .foregroundStyle(selected ? HydraColors.muted : HydraColors.disabled)
                            .frame(width: Self.starTarget, height: 48)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(rateStars(score)), \(scoreLabel(score))")
                    .accessibilityAddTraits(score == draft.score ? .isSelected : [])
                }
            }
            // Sliding a finger along the stars picks whichever one it's over.
            .simultaneousGesture(
                DragGesture(minimumDistance: 10).onChanged { drag in
                    let score = Self.score(at: drag.location.x)
                    if score != draft.score { pick(score) }
                }
            )
            if (1...5).contains(draft.score) {
                Text(scoreLabel(draft.score))
                    .font(HydraFont.labelLarge)
                    .foregroundStyle(HydraColors.body)
                    .padding(.leading, 8)
            }
        }
        .padding(.horizontal, -12)
    }

    private static let starTarget: CGFloat = 48

    /// The star under `x`, along the row of star targets.
    static func score(at x: CGFloat) -> Int {
        min(max(Int((x / starTarget).rounded(.down)), 0), 4) + 1
    }

    private func pick(_ score: Int) {
        // Each star the score lands on ticks, so sliding across them clicks like a dial.
        if score != draft.score { HydraHaptics.tick() }
        onScoreChange(score)
    }

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
        return VStack(alignment: .trailing, spacing: 4) {
            TextField(
                "",
                text: Binding(get: { draft.text }, set: { onTextChange($0) }),
                prompt: Text("What did you think of the game?", bundle: #bundle).foregroundStyle(HydraColors.placeholder),
                axis: .vertical
            )
            .lineLimit(6...12)
            .font(HydraFont.body)
            .foregroundStyle(HydraColors.muted)
            .tint(HydraColors.muted)
            .textInputAutocapitalization(.sentences)
            .focused($focused)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(minHeight: 140, alignment: .topLeading)
            .background(HydraColors.background, in: shape)
            .overlay(shape.strokeBorder(focused ? HydraColors.muted : HydraColors.border, lineWidth: 1))
            .contentShape(shape)
            .onTapGesture { focused = true }
            .accessibilityLabel(String(localized: "What did you think of the game?", bundle: #bundle))
            Text(verbatim: "\(ReviewComposer.length(of: draft.text))/1000")
                .font(.caption)
                .foregroundStyle(HydraColors.secondary)
                .padding(.trailing, 16)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Shows `ReviewSheet` while `draft.isOpen`; a swipe down calls `onDismiss`, like the scrim tap on Android.
    func reviewSheet(
        gameTitle: String,
        draft: ReviewDraft,
        onScoreChange: @escaping @MainActor (Int) -> Void,
        onTextChange: @escaping @MainActor (String) -> Void,
        onSubmit: @escaping @MainActor () -> Void,
        onDismiss: @escaping @MainActor () -> Void
    ) -> some View {
        hydraSheet(isPresented: Binding(get: { draft.isOpen }, set: { if !$0 { onDismiss() } })) {
            ReviewSheet(
                gameTitle: gameTitle,
                draft: draft,
                onScoreChange: onScoreChange,
                onTextChange: onTextChange,
                onSubmit: onSubmit
            )
        }
    }

    /// `reviewSheet` driven by a `ReviewComposer`.
    func reviewSheet(gameTitle: String, composer: ReviewComposer, onSubmit: @escaping @MainActor () -> Void) -> some View {
        reviewSheet(
            gameTitle: gameTitle,
            draft: composer.draft,
            onScoreChange: composer.setScore,
            onTextChange: composer.setText,
            onSubmit: onSubmit,
            onDismiss: composer.dismiss
        )
    }
}

/// "Very negative" … "Very positive".
func scoreLabel(_ score: Int) -> String {
    switch score {
    case 1: String(localized: "Very negative", bundle: #bundle)
    case 2: String(localized: "Negative", bundle: #bundle)
    case 3: String(localized: "Neutral", bundle: #bundle)
    case 4: String(localized: "Positive", bundle: #bundle)
    default: String(localized: "Very positive", bundle: #bundle)
    }
}

/// "1 review", "12 reviews".
func reviewsCount(_ count: Int) -> String { String(localized: "\(count) reviews", bundle: #bundle) }

/// "1 star", "4 stars".
func scoreStars(_ score: Int) -> String { String(localized: "\(score) stars", bundle: #bundle) }

/// "Rate 1 star", "Rate 4 stars".
func rateStars(_ score: Int) -> String { String(localized: "Rate \(score) stars", bundle: #bundle) }

// MARK: - Previews

#Preview("Reviews header") {
    ScrollView {
        VStack(spacing: 16) {
            ReviewsHeader(summary: ReviewSummary(average: 4.3, count: 1_284, distribution: [5: 800, 4: 300, 3: 120, 2: 40, 1: 24]), onRate: { _ in })
            ReviewsHeader(summary: ReviewSummary(average: 3.5, count: 2), onRate: nil, locked: true)
            ReviewsHeader(summary: ReviewSummary(average: nil, count: 0), onRate: { _ in })
            ReviewPromptBalloon(onLater: {}, onYes: {}).padding(.horizontal, 12)
            SummaryCard(summary: ReviewSummary(average: 4.5, count: 2, distribution: [5: 1, 4: 1]), framed: false)
                .padding(.horizontal, 16)
        }
    }
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}

#Preview("Review sheet") {
    @Previewable @State var composer: ReviewComposer = {
        let composer = ReviewComposer()
        composer.open(score: 4)
        return composer
    }()
    Color.clear
        .reviewSheet(gameTitle: "The Witcher 3: Wild Hunt", composer: composer, onSubmit: {})
        .background(HydraColors.background)
        .preferredColorScheme(.dark)
}
