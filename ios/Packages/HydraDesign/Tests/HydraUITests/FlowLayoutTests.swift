import SwiftUI
import Testing
@testable import HydraUI

@Suite struct FlowLayoutTests {
    /// A label 300 pt wide on one line that wraps onto 20 pt lines when it gets less.
    private func label(_ ideal: CGFloat) -> (ProposedViewSize) -> CGSize {
        { proposal in
            guard let width = proposal.width, width < ideal else { return CGSize(width: ideal, height: 20) }
            return CGSize(width: width, height: (ideal / width).rounded(.up) * 20)
        }
    }

    @Test func childrenWrapOntoNewLines() {
        let sizes = [CGSize(width: 60, height: 24), CGSize(width: 60, height: 30), CGSize(width: 60, height: 24)]
        let lines = FlowLayout.lines(count: 3, width: 140, spacing: 8) { index, _ in sizes[index] }
        #expect(lines.map { $0.items.map(\.index) } == [[0, 1], [2]])
        #expect(lines.map(\.height) == [30, 24])
        #expect(FlowLayout.size(of: lines, lineSpacing: 8, proposedWidth: 140) == CGSize(width: 128, height: 62))
    }

    /// The bug: a long label got the row's width but kept its one-line height, so its wrapped
    /// lines clipped or ran into the next row.
    @Test func aLabelWiderThanTheRowIsMeasuredAtTheRowsWidth() {
        let long = label(300)
        let lines = FlowLayout.lines(count: 2, width: 130, spacing: 8) { index, proposal in
            index == 0 ? long(proposal) : CGSize(width: 40, height: 20)
        }
        #expect(lines.count == 2)
        #expect(lines[0].items[0].size == CGSize(width: 130, height: 60))
        #expect(lines[0].height == 60)
        #expect(FlowLayout.size(of: lines, lineSpacing: 8, proposedWidth: 130).height == 88)
    }

    @Test func unlimitedWidthNeverWraps() {
        let lines = FlowLayout.lines(count: 2, width: .infinity, spacing: 8) { _, _ in CGSize(width: 500, height: 20) }
        #expect(lines.count == 1)
        #expect(lines[0].width == 1_008)
    }

    /// Real text at an accessibility size: the flow is as tall as the same labels stacked at the
    /// row's width, so nothing clips.
    @MainActor @Test func longLabelsAtLargeTextKeepTheirWrappedHeight() throws {
        let long = "Exploration, open world and a story that branches with every choice"
        let width: CGFloat = 160
        let flow = FlowLayout(spacing: 8, lineSpacing: 8) {
            Text(long)
            Text("RPG")
        }
        let stacked = VStack(alignment: .leading, spacing: 8) {
            Text(long)
            Text("RPG")
        }
        let flowHeight = try #require(height(of: flow, width: width))
        let stackedHeight = try #require(height(of: stacked, width: width))
        let oneLine = try #require(height(of: Text("RPG"), width: width))
        #expect(stackedHeight > oneLine * 3, "the long label wraps")
        #expect(abs(flowHeight - stackedHeight) <= 1)
    }

    @MainActor private func height(of view: some View, width: CGFloat) -> CGFloat? {
        let renderer = ImageRenderer(content: view.frame(width: width).dynamicTypeSize(.accessibility2))
        renderer.scale = 1
        return renderer.cgImage.map { CGFloat($0.height) }
    }
}
