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

    @Test func aRowThatFitsCantPage() {
        let fits = RowPageGeometry(offset: 0, contentWidth: 200, containerWidth: 300)
        #expect(!fits.canScrollBackward)
        #expect(!fits.canScrollForward)
    }
}
