import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Android's SubpageUi.kt: shared chrome of the game's "See all" pages. The artwork hero runs under
// the glass navigation bar; its overline and logo scroll away and the bar's title fades in once
// the hero has gone under it. iOS bars never fill, so Android's fill-on-scroll is the soft scroll
// edge instead.

enum SubpageMetrics {
    static let heroHeight: CGFloat = 232
    /// Scroll at which the hero is under the top bar: the artwork has faded out.
    static let heroCollapse: CGFloat = heroHeight - 96
    /// Roughly the overline and logo together; they fade out as they slide under the top bar.
    static let heroTextHeight: CGFloat = 96
    static let heroTextTop: CGFloat = heroHeight - 12 - heroTextHeight
    static let logoSize = CGSize(width: 176, height: 72)
}

extension VerticalAlignment {
    /// Compose's `BiasAlignment(0f, -0.45f)`: a little above the centre, where game heroes keep
    /// their subject.
    private enum HeroArtwork: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height * 0.275 }
    }

    static let heroArtwork = VerticalAlignment(HeroArtwork.self)
}

/// Artwork with an uppercase `overline` ("ACHIEVEMENTS") above the game logo, fading into the
/// page. The artwork stays pinned and fades out as the list scrolls, and zooms to fill the space
/// when it's pulled down; the text scrolls away, fading as it slides under the bar.
struct SubpageHero: View {
    let game: Game
    let overline: String
    let bar: HeroBarState

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            ZStack {
                RemoteImage(game.heroUrl ?? game.coverUrl, alignment: Alignment(horizontal: .center, vertical: .heroArtwork)) {
                    HydraColors.surfaceLow
                } failure: {
                    HydraColors.surfaceLow
                }
                // Status bar scrim stays with the artwork.
                LinearGradient(
                    stops: [.init(color: HydraColors.background.opacity(0.6), location: 0), .init(color: .clear, location: 0.32)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .heroStretch(pull: bar.pull)
            .heroScrollFade(scrolled: bar.scrolled, fadeDistance: SubpageMetrics.heroCollapse)
            // The bottom fade rides with the hero, so the artwork always melts into the content.
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: HydraColors.background.opacity(0.05), location: 0.32),
                    .init(color: HydraColors.background.opacity(0.35), location: 0.62),
                    .init(color: HydraColors.background, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            VStack(alignment: .leading, spacing: 6) {
                Text(overline)
                    .textCase(.uppercase)
                    .font(HydraFont.overline)
                    .tracking(HydraFont.Tracking.overline)
                    .foregroundStyle(HydraColors.body)
                    .accessibilityAddTraits(.isHeader)
                if let logo = game.logoUrl {
                    RemoteImage(logo, accessibilityLabel: game.title, contentMode: .fit, alignment: .bottomLeading) {
                        Color.clear
                    } failure: {
                        title
                    }
                    .frame(width: SubpageMetrics.logoSize.width, height: SubpageMetrics.logoSize.height)
                } else {
                    title
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            .opacity(1 - bar.slidUnder(top: SubpageMetrics.heroTextTop, length: SubpageMetrics.heroTextHeight))
            .opacity(1 - bar.pulled)
        }
        .frame(height: SubpageMetrics.heroHeight)
        .frame(maxWidth: .infinity)
        .heroRefreshSpinner(pull: bar.pull)
    }

    private var title: some View {
        Text(game.title)
            .font(HydraFont.titleLarge)
            .tracking(HydraFont.Tracking.title)
            .foregroundStyle(HydraColors.muted)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .bottomLeading)
    }
}

/// A ring with a rounded arc, 96 pt by default; `content` sits in the middle.
struct ProgressRing<Content: View>: View {
    let progress: Double
    var size: CGFloat = 96
    var lineWidth: CGFloat = 8
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Circle()
                .inset(by: lineWidth / 2)
                .stroke(HydraColors.track, lineWidth: lineWidth)
            Circle()
                .inset(by: lineWidth / 2)
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(HydraColors.muted, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(progress > 0 ? 1 : 0)
            content
        }
        .frame(width: size, height: size)
    }
}

extension View {
    /// One row of a card split across lazy rows: `isFirst` and `isLast` get the rounded corners,
    /// and the hairline is drawn so the segments read as a single `HydraCard`.
    func cardSegment(isFirst: Bool, isLast: Bool, radius: CGFloat = HydraRadius.card) -> some View {
        let top = isFirst ? radius : 0
        let bottom = isLast ? radius : 0
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: top,
            bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom,
            topTrailingRadius: top,
            style: .continuous
        )
        return background(HydraColors.surfaceLow)
            .overlay {
                // Open ends reach past the bounds so the clip hides their corners.
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(HydraColors.border, lineWidth: 1)
                    .padding(.top, isFirst ? 0 : -radius * 2)
                    .padding(.bottom, isLast ? 0 : -radius * 2)
            }
            .clipShape(shape)
    }

    /// Android's `SubpageTopBar` on iOS: the title in the glass bar fades in once the hero has
    /// gone under it. `bar` nil keeps the bar empty (loading and error states).
    func subpageNavigation(title: String, bar: HeroBarState?) -> some View {
        let shown = bar?.title(top: SubpageMetrics.heroHeight) ?? 0
        return navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title)
                        .font(HydraFont.titleMedium)
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                        .opacity(shown)
                        .accessibilityHidden(shown == 0)
                }
            }
    }
}

/// A lazy list whose first item, the `hero`, runs up under the status bar and the glass
/// navigation bar (unless `heroUnderBar` is false). `bar` follows the scroll, measured from the
/// hero's top edge like Android's `HeroBarState`.
struct SubpageScroll<Hero: View, Content: View>: View {
    @Binding var bar: HeroBarState
    @Binding var position: ScrollPosition
    var heroUnderBar = true
    @ViewBuilder let hero: Hero
    @ViewBuilder let content: Content

    /// The bar's height over the content: the status bar plus the navigation bar.
    @State private var topInset: CGFloat = 0

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                hero
                    .padding(.top, heroUnderBar ? -topInset : 0)
                    .id(SubpageScrollID.hero)
                content
            }
            .padding(.bottom, 24)
        }
        .scrollPosition($position)
        .scrollEdgeEffectStyle(.soft, for: .top)
        // Not the scroll view's content inset, which also makes room for the refresh spinner.
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .trackHeroBar($bar, barBottom: heroUnderBar ? topInset : 0, restInset: topInset)
    }
}

enum SubpageScrollID: Hashable {
    case hero
}

/// Skeleton for the hero and summary while the game loads.
struct SubpageLoading: View {
    var body: some View {
        let block = HydraColors.surfaceLow
        VStack(alignment: .leading, spacing: 0) {
            block.frame(height: SubpageMetrics.heroHeight)
            VStack(alignment: .leading, spacing: 12) {
                Circle().fill(block).frame(width: 96, height: 96)
                RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous).fill(block).frame(height: 48)
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: HydraRadius.card, style: .continuous).fill(block).frame(height: 76)
                }
            }
            .padding(16)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .top)
        .accessibilityHidden(true)
    }
}

/// The full-page states: the game isn't in the catalogue, or it couldn't load.
struct SubpageGameError: View {
    let notFound: Bool
    let onRetry: @MainActor () -> Void

    var body: some View {
        if notFound {
            EmptyState(icon: .search, title: String(localized: "Game not found", bundle: #bundle), message: String(localized: "This game isn't in the catalogue.", bundle: #bundle))
        } else {
            EmptyState(icon: .info, title: String(localized: "Couldn't load this game", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)) {
                Button(String(localized: "Retry", bundle: #bundle), action: onRetry).hydraButton(.primary)
            }
        }
    }
}

/// A sort button that opens a menu of `options` with the selected one checked: "⇅ Recent".
struct SubpageSortMenu<Option: Hashable>: View {
    let selected: Option
    let options: [Option]
    let label: (Option) -> String
    let onSelect: @MainActor (Option) -> Void

    var body: some View {
        Menu {
            Picker(selection: Binding(get: { selected }, set: { onSelect($0) })) {
                ForEach(options, id: \.self) { option in
                    Text(label(option)).tag(option)
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
        } label: {
            Label(label(selected), hydraIcon: .sort)
                .labelStyle(SortLabelStyle())
        }
        .menuStyle(.button)
        .hydraButton(.text(color: HydraColors.body))
        .accessibilityLabel(String(localized: "Sort: \(label(selected))", bundle: #bundle))
    }
}

private struct SortLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.imageScale(.small)
            configuration.title
        }
        .font(HydraFont.labelLarge)
        .padding(.horizontal, 4)
    }
}

/// A page spinner: the first page of a list, or the next one at its end.
struct PageSpinner: View {
    var body: some View {
        ProgressView()
            .tint(HydraColors.muted)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
    }
}

/// "Couldn't load …" with Retry, at the end of a list whose next page failed.
struct PageError: View {
    let message: String
    let onRetry: @MainActor () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(message)
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
            Button(String(localized: "Retry", bundle: #bundle), action: onRetry).hydraButton(.text(color: HydraColors.muted))
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 64)
        .padding(.horizontal, 16)
    }
}

/// The profile a review's or a reply's author opens.
func profileRoute(_ user: UserSummary) -> AppRoute {
    .profile(
        userId: user.id,
        displayName: user.displayName,
        avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
        isCloudSubscriber: user.isCloudSubscriber
    )
}

#if DEBUG
/// Whether `-HydraOpen` asks for `state`.
func debugOpens(_ state: String) -> Bool {
    DebugOpen.contains(state)
}
#endif

// MARK: - Previews

#Preview("Subpage hero") {
    @Previewable @State var bar = HeroBarState()
    @Previewable @State var position = ScrollPosition()
    NavigationStack {
        SubpageScroll(bar: $bar, position: $position) {
            SubpageHero(game: FakeData.witcher, overline: "Achievements", bar: bar)
        } content: {
            ProgressRing(progress: 0.62) {
                Text(verbatim: "62%").font(HydraFont.titleLarge.weight(.bold))
            }
            .padding(16)
            ForEach(0..<12, id: \.self) { index in
                Text(verbatim: "Row \(index)")
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .padding(.horizontal, 14)
                    .cardSegment(isFirst: index == 0, isLast: index == 11)
                    .padding(.horizontal, 16)
            }
        }
        .subpageNavigation(title: "Achievements", bar: bar)
        .background(HydraColors.background)
    }
    .foregroundStyle(HydraColors.muted)
    .preferredColorScheme(.dark)
}

#Preview("Subpage loading") {
    NavigationStack {
        SubpageLoading()
            .subpageNavigation(title: "Achievements", bar: nil)
            .background(HydraColors.background)
    }
    .preferredColorScheme(.dark)
}
