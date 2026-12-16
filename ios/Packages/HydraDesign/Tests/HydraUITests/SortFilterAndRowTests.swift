import Foundation
import Testing
@testable import HydraUI

@Suite struct SheetChipTests {
    @Test func leadingIconIsTheChipsOwnElseACheckWhenSelected() {
        #expect(sheetChipLeadingIcon(icon: nil, selected: false) == nil)
        #expect(sheetChipLeadingIcon(icon: nil, selected: true) == .check)
        #expect(sheetChipLeadingIcon(icon: .folder, selected: false) == .folder)
        #expect(sheetChipLeadingIcon(icon: .folder, selected: true) == .folder)
    }
}

@Suite struct RowPageGeometryTests {
    /// 1,000 pt of items in a 300 pt row with 16 pt margins.
    private func row(at offset: CGFloat) -> RowPageGeometry {
        RowPageGeometry(offset: offset, contentWidth: 1_000, containerWidth: 300, leadingInset: 16, trailingInset: 16)
    }

    @Test func atTheStartOnlyForwardWorks() {
        let start = row(at: -16)
        #expect(!start.canScrollBackward)
        #expect(start.canScrollForward)
        #expect(start.nextPageOffset == CGFloat(252), "a page is the width between the margins")
    }

    @Test func pagesStopAtTheEnds() {
        let nearEnd = row(at: 600)
        #expect(nearEnd.nextPageOffset == 716)
        let end = row(at: 716)
        #expect(!end.canScrollForward)
        #expect(end.canScrollBackward)
        #expect(row(at: 100).previousPageOffset == -16)
    }

    /// Three items fill the 368 pt between 16 pt margins with 8 pt gaps, as wide layouts size them.
    @Test func filledPagesLandTheNextItemOnTheMargin() {
        let width: CGFloat = (368 - 16) / 3
        let sized = RowPageGeometry(offset: -16, contentWidth: 10 * width + 9 * 8, containerWidth: 400, leadingInset: 16, trailingInset: 16, itemWidth: width, itemSpacing: 8)
        // Item 3 starts at 3 × (width + 8) = 376: one gap past a page.
        #expect(abs(sized.nextPageOffset - 360) < 0.001)
        let unsized = RowPageGeometry(offset: -16, contentWidth: 10 * width + 9 * 8, containerWidth: 400, leadingInset: 16, trailingInset: 16, itemSpacing: 8)
        #expect(abs(unsized.nextPageOffset - 360) < 0.001)
        var second = sized
        second.offset = 360
        #expect(abs(second.previousPageOffset - -16) < 0.001)
        #expect(abs(second.nextPageOffset - (-16 + 6 * (width + 8))) < 0.001)
    }

    /// 150 pt covers 8 pt apart in a 392 pt phone row: two whole covers and part of a third.
    @Test func peekingRowsPageByTheItemsFullyInView() {
        var row = RowPageGeometry(offset: -16, contentWidth: 10 * 150 + 9 * 8, containerWidth: 392, leadingInset: 16, trailingInset: 16, itemWidth: 150, itemSpacing: 8)
        #expect(row.itemPaging?.first == 0 && row.itemPaging?.fullyInView == 2)
        #expect(row.nextPageOffset == CGFloat(-16 + 2 * 158), "the cut-off third cover comes in on the margin")
        // Scrolled by hand to mid-cover: the half-shown cover counts as first, not as in view.
        row.offset = -16 + 158 + 75
        #expect(row.itemPaging?.first == 1 && row.itemPaging?.fullyInView == 1)
        #expect(row.nextPageOffset == CGFloat(-16 + 2 * 158))
        #expect(row.previousPageOffset == CGFloat(-16))
        // Resting in a gap: the next cover is the first visible one.
        row.offset = -16 + 153
        #expect(row.itemPaging?.first == 1)
        // A cover wider than the row still pages one at a time.
        let wide = RowPageGeometry(offset: 0, contentWidth: 2_000, containerWidth: 300, itemWidth: 400, itemSpacing: 8)
        #expect(wide.itemPaging?.fullyInView == 1)
        #expect(wide.nextPageOffset == CGFloat(408))
    }

    @Test func aRowThatFitsCantPage() {
        let fits = RowPageGeometry(offset: 0, contentWidth: 200, containerWidth: 300)
        #expect(!fits.canScrollBackward)
        #expect(!fits.canScrollForward)
    }
}
