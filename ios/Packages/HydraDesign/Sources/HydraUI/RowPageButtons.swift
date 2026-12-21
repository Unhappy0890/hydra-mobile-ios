import SwiftUI
import Observation
import HydraDesign
import HydraData

/// Android's `LazyListState` as far as `RowPageButtons` needs it: where a horizontal row is
/// scrolled and how wide it is. Attach it to the row with `rowPager(_:)`.
///
/// ```swift
/// @State private var pager = RowPagerState()
/// SectionHeader("Recently played") { RowPageButtons(state: pager) }
/// ScrollView(.horizontal) { LazyHStack { … } }.rowPager(pager)
/// ```
@MainActor @Observable
public final class RowPagerState {
    /// Bound to the row's scroll position.
    public var position = ScrollPosition()
    /// The row's scroll geometry, kept current by `rowPager(_:)`.
    public internal(set) var geometry = RowPageGeometry()

    public init() {}

    public var canScrollBackward: Bool { geometry.canScrollBackward }
    public var canScrollForward: Bool { geometry.canScrollForward }

    /// Scrolls back by what's in view.
    public func pageBackward(reduceMotion: Bool = false) {
        scroll(to: geometry.previousPageOffset, reduceMotion: reduceMotion)
    }

    /// Scrolls on by what's in view.
    public func pageForward(reduceMotion: Bool = false) {
        scroll(to: geometry.nextPageOffset, reduceMotion: reduceMotion)
    }

    private func scroll(to x: CGFloat, reduceMotion: Bool) {
        withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
            position.scrollTo(x: x)
        }
    }
}

/// A horizontal row's scroll geometry and the paging rules on it. Android pages by the items
/// fully in view, landing the next one on the row's leading margin. Given the items' width and
/// spacing (alike items, as every paged row has) this does exactly that; without them a page is
/// the visible width plus one gap, which lands the same way when the items fill the width, as
/// wide layouts size them to.
public struct RowPageGeometry: Equatable, Sendable {
    /// The scroll offset: `-leadingInset` at the start.
    public var offset: CGFloat
    public var contentWidth: CGFloat
    public var containerWidth: CGFloat
    public var leadingInset: CGFloat
    public var trailingInset: CGFloat
    /// Each item's width, when they're all alike; nil pages by the visible width.
    public var itemWidth: CGFloat?
    /// The gap between items (the stack's spacing).
    public var itemSpacing: CGFloat

    public init(
        offset: CGFloat = 0,
        contentWidth: CGFloat = 0,
        containerWidth: CGFloat = 0,
        leadingInset: CGFloat = 0,
        trailingInset: CGFloat = 0,
        itemWidth: CGFloat? = nil,
        itemSpacing: CGFloat = 0
    ) {
        self.offset = offset
        self.contentWidth = contentWidth
        self.containerWidth = containerWidth
        self.leadingInset = leadingInset
        self.trailingInset = trailingInset
        self.itemWidth = itemWidth
        self.itemSpacing = itemSpacing
    }

    private static let tolerance: CGFloat = 0.5

    var minOffset: CGFloat { -leadingInset }
    var maxOffset: CGFloat { max(contentWidth + trailingInset - containerWidth, minOffset) }
    /// The width the items show in, between the content margins.
    var pageWidth: CGFloat { max(containerWidth - leadingInset - trailingInset, 1) }

    public var canScrollBackward: Bool { offset > minOffset + Self.tolerance }
    public var canScrollForward: Bool { offset < maxOffset - Self.tolerance }

    var previousPageOffset: CGFloat {
        guard let paging = itemPaging else { return max(offset - pageWidth - itemSpacing, minOffset) }
        return max(minOffset + CGFloat(max(paging.first - paging.fullyInView, 0)) * paging.stride, minOffset)
    }

    var nextPageOffset: CGFloat {
        guard let paging = itemPaging else { return min(offset + pageWidth + itemSpacing, maxOffset) }
        return min(minOffset + CGFloat(paging.first + paging.fullyInView) * paging.stride, maxOffset)
    }

    /// Android's `firstVisibleItemIndex` and `itemsFullyInView()` for alike items: the first item
    /// reaching past the leading margin, and how many sit wholly between the margins (at least one).
    var itemPaging: (first: Int, fullyInView: Int, stride: CGFloat)? {
        guard let itemWidth, itemWidth > 0 else { return nil }
        let stride = itemWidth + max(itemSpacing, 0)
        let scrolled = offset - minOffset
        let tolerance = Self.tolerance
        let first = max(Int(((scrolled - itemWidth + tolerance) / stride).rounded(.down)) + 1, 0)
        var fullyInView = 0
        var index = first
        while CGFloat(index) * stride + itemWidth <= scrolled + pageWidth + tolerance {
            if CGFloat(index) * stride >= scrolled - tolerance { fullyInView += 1 }
            index += 1
        }
        return (first, max(fullyInView, 1), stride)
    }
}

extension View {
    /// Lets `RowPageButtons(state:)` page this horizontal scroll view. Pass the items' width and
    /// the stack's spacing (alike items) to page by the items fully in view, as Android does.
    public func rowPager(_ state: RowPagerState, itemWidth: CGFloat? = nil, spacing: CGFloat = 0) -> some View {
        modifier(RowPagerTracking(state: state, itemWidth: itemWidth, spacing: spacing))
    }
}

private struct RowPagerTracking: ViewModifier {
    @Bindable var state: RowPagerState
    let itemWidth: CGFloat?
    let spacing: CGFloat

    func body(content: Content) -> some View {
        content
            .scrollPosition($state.position)
            .onScrollGeometryChange(for: RowPageGeometry.self) { geometry in
                RowPageGeometry(
                    offset: geometry.contentOffset.x,
                    contentWidth: geometry.contentSize.width,
                    containerWidth: geometry.containerSize.width,
                    leadingInset: geometry.contentInsets.leading,
                    trailingInset: geometry.contentInsets.trailing,
                    itemWidth: itemWidth,
                    itemSpacing: spacing
                )
            } action: { _, geometry in
                state.geometry = geometry
            }
    }
}

/// ‹ › buttons that page a horizontal row by what's in view. Wide layouts size row items so a
/// page fills the width with nothing peeking in, so these show there is more; nothing shows
/// while the whole row fits.
public struct RowPageButtons: View {
    private let state: RowPagerState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(state: RowPagerState) {
        self.state = state
    }

    public var body: some View {
        if state.canScrollBackward || state.canScrollForward {
            HStack(spacing: 8) {
                Button {
                    state.pageBackward(reduceMotion: reduceMotion)
                } label: {
                    Label(String(localized: "Show previous", bundle: #bundle), hydraIcon: .chevronLeft)
                }
                // Each button reads its own enabled state for the glyph's tint.
                .hydraIconButton(.glass, size: .small)
                .disabled(!state.canScrollBackward)
                Button {
                    state.pageForward(reduceMotion: reduceMotion)
                } label: {
                    Label(String(localized: "Show more", bundle: #bundle), hydraIcon: .chevronRight)
                }
                .hydraIconButton(.glass, size: .small)
                .disabled(!state.canScrollForward)
            }
            .labelStyle(.iconOnly)
        }
    }
}

#Preview("Row page buttons") {
    @Previewable @State var pager = RowPagerState()
    VStack(alignment: .leading, spacing: 8) {
        SectionHeader("Recently played") { RowPageButtons(state: pager) }
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                ForEach(Array(FakeData.games.enumerated()), id: \.offset) { _, game in
                    GameCover(url: game.coverUrl, width: 120)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .rowPager(pager)
    }
    .hydraUIPreview(padding: 0)
}
