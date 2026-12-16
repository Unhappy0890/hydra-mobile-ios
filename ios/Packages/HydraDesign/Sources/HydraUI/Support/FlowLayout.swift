import SwiftUI

/// Compose's `FlowRow`: lays children out left to right, wrapping onto new lines.
///
/// A child wider than the row (a long label, large text) gets the row's width, as `FlowRow`
/// measures each child with the row's max width, and is measured again at that width so its
/// wrapped height counts: its line grows rather than clipping or overlapping the next.
public struct FlowLayout: Layout {
    public var spacing: CGFloat
    public var lineSpacing: CGFloat

    public init(spacing: CGFloat = 8, lineSpacing: CGFloat = 8) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(subviews, width: proposal.width ?? .infinity)
        return Self.size(of: lines, lineSpacing: lineSpacing, proposedWidth: proposal.width)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for item in line.items {
                let size = item.size
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y + (line.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    struct Line: Equatable {
        var items: [Item] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    struct Item: Equatable {
        var index: Int
        var size: CGSize
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Line] {
        Self.lines(count: subviews.count, width: width, spacing: spacing) { index, proposal in
            subviews[index].sizeThatFits(proposal)
        }
    }

    /// The lines `count` children make in `width`. `measure` sizes child `index` for a proposal:
    /// first unconstrained, then, for one wider than the row, at the row's width.
    static func lines(count: Int, width: CGFloat, spacing: CGFloat, measure: (Int, ProposedViewSize) -> CGSize) -> [Line] {
        var lines: [Line] = []
        var line = Line()
        for index in 0..<count {
            var size = measure(index, .unspecified)
            if size.width > width {
                size = measure(index, ProposedViewSize(width: width, height: nil))
                size.width = min(size.width, width)
            }
            let next = line.items.isEmpty ? size.width : line.width + spacing + size.width
            if next > width, !line.items.isEmpty {
                lines.append(line)
                line = Line()
            }
            line.width = line.items.isEmpty ? size.width : line.width + spacing + size.width
            line.height = max(line.height, size.height)
            line.items.append(Item(index: index, size: size))
        }
        if !line.items.isEmpty { lines.append(line) }
        return lines
    }

    static func size(of lines: [Line], lineSpacing: CGFloat, proposedWidth: CGFloat?) -> CGSize {
        let width = lines.map(\.width).max() ?? 0
        let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(lines.count - 1, 0))
        return CGSize(width: proposedWidth.map { min($0, width) } ?? width, height: height)
    }
}
