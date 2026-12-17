import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

enum Pegi {
    static let labelsURL = URL(string: "https://pegi.info/what-do-the-labels-mean")!

    /// The label colours: green for 3 and 7, amber for 12 and 16, red for 18.
    static func tone(_ age: Int) -> Color {
        if age >= 18 { return Color(hex: 0xE2001A) }
        if age >= 12 { return Color(hex: 0xF39200) }
        return Color(hex: 0x57A639)
    }
}

/// "PEGI 16" chip, the height of a `HydraTag`.
struct PegiChip: View {
    let rating: PegiRating
    @ScaledMetric private var height: CGFloat = 20

    var body: some View {
        let tone = Pegi.tone(rating.age)
        HStack(spacing: 0) {
            Text("PEGI")
                .font(HydraFont.labelSmall)
                .tracking(0.4)
                .foregroundStyle(HydraColors.body)
                .padding(.leading, 6)
                .padding(.trailing, 5)
            Text(String(rating.age))
                .font(HydraFont.labelSmall.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 4)
                .frame(minWidth: 20, maxHeight: .infinity)
                .background(tone)
        }
        .frame(height: height)
        .clipShape(.hydraRounded(HydraRadius.extraSmall))
        .overlay(RoundedRectangle(cornerRadius: HydraRadius.extraSmall, style: .continuous).strokeBorder(tone.opacity(0.5), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("PEGI \(rating.age)")
    }
}

/// Last row of the Details card: descriptors, the chip and a chevron into `PegiSheet`.
struct AgeRatingRow: View {
    let rating: PegiRating
    let onClick: @MainActor () -> Void

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 8) {
                Text("Age rating")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                Text(rating.descriptors.joined(separator: ", "))
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.leading, 8)
                PegiChip(rating: rating)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(HydraColors.secondary)
            }
            .padding(.leading, 14)
            .padding(.trailing, 10)
            .padding(.vertical, 12)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Show age rating")
    }
}

/// What the rating means: the big label, its content descriptors and a link to PEGI's own
/// explanation.
struct PegiSheet: View {
    let rating: PegiRating
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 16) {
                    PegiBadge(age: rating.age)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("PEGI \(rating.age)")
                            .font(HydraFont.titleLarge)
                            .foregroundStyle(HydraColors.muted)
                            .accessibilityAddTraits(.isHeader)
                        Text("Suitable for ages \(rating.age) and over")
                            .font(HydraFont.body)
                            .foregroundStyle(HydraColors.secondary)
                    }
                }
                if !rating.descriptors.isEmpty {
                    Text("CONTENT")
                        .font(HydraFont.overline)
                        .tracking(HydraFont.Tracking.overline)
                        .foregroundStyle(HydraColors.secondary)
                        .padding(.top, 24)
                        .accessibilityAddTraits(.isHeader)
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(rating.descriptors, id: \.self) { DescriptorTag(text: $0) }
                    }
                    .padding(.top, 8)
                }
                HydraDivider()
                    .padding(.top, 20)
                Text("PEGI rates games for Europe. Ratings in other regions can differ.")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .padding(.top, 16)
                Button {
                    openURL(Pegi.labelsURL)
                } label: {
                    Label("What PEGI ratings mean", hydraIcon: .externalLink)
                        .frame(maxWidth: .infinity)
                }
                .hydraButton(.outline)
                .padding(.top, 16)
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// 56 pt label: the age over a small "PEGI", on the rating's tone. Decorative: the heading beside
/// it already says "PEGI 16".
private struct PegiBadge: View {
    let age: Int

    var body: some View {
        VStack(spacing: 0) {
            Text(String(age))
                .font(.system(size: 24, weight: .bold))
            Text("PEGI")
                .font(.system(size: 9, weight: .bold))
                .tracking(0.7)
        }
        .foregroundStyle(.white)
        .frame(width: 56, height: 56)
        .background(Pegi.tone(age), in: .hydraRounded(HydraRadius.medium))
        .accessibilityHidden(true)
    }
}

private struct DescriptorTag: View {
    let text: String
    @ScaledMetric private var height: CGFloat = 32

    var body: some View {
        Text(text)
            .font(HydraFont.bodySmall)
            .foregroundStyle(HydraColors.body)
            .padding(.horizontal, 10)
            .frame(minHeight: height)
            .background(HydraColors.surfaceHigh, in: .hydraRounded(HydraRadius.medium))
            .overlay(RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous).strokeBorder(HydraColors.border, lineWidth: 1))
    }
}

#Preview("PEGI sheet") {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            PegiSheet(rating: PegiRating(age: 18, descriptors: ["Violence", "Bad Language", "In-Game Purchases"]))
                .presentationDetents([.medium])
        }
        .preferredColorScheme(.dark)
}

#Preview("PEGI row") {
    VStack {
        AgeRatingRow(rating: PegiRating(age: 16, descriptors: ["Violence"])) {}
        AgeRatingRow(rating: PegiRating(age: 7)) {}
        AgeRatingRow(rating: PegiRating(age: 12, descriptors: ["Fear"])) {}
    }
    .background(HydraColors.surfaceLow)
    .padding()
    .background(HydraColors.background)
    .preferredColorScheme(.dark)
}
