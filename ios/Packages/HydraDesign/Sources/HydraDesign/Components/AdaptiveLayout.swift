import CoreGraphics

/// Android's AdaptiveLayout.kt: widths at which layouts change and the column math shared by
/// grids and horizontal rows, so cover rows line up with the library grid.
public enum AdaptiveLayout {
    /// Windows at least this wide (iPad, landscape Pro Max) size rows and grids from column counts.
    public static let wideLayoutMinWidth: CGFloat = 600
    /// Windows at least this wide fit a toolbar's search, filters and sort on one line.
    public static let expandedLayoutMinWidth: CGFloat = 840
    /// Narrowest 2:3 cover in grids and cover rows: 2 columns on a phone, 8 on an 11" iPad in landscape.
    public static let minCoverWidth: CGFloat = 136
    public static let largeTextScale: CGFloat = 1.3

    /// How many columns at least `minWidth` wide fit `available`, `spacing` apart (at least 1).
    /// Same math as `GridItem(.adaptive(minimum:))` and Compose's `GridCells.Adaptive`.
    public static func columnCount(available: CGFloat, minWidth: CGFloat, spacing: CGFloat) -> Int {
        guard minWidth + spacing > 0 else { return 1 }
        return max(Int(((available + spacing) / (minWidth + spacing)).rounded(.down)), 1)
    }

    /// Width of each column when as many columns at least `minWidth` wide as fit share `available`.
    public static func adaptiveColumnWidth(available: CGFloat, minWidth: CGFloat, spacing: CGFloat) -> CGFloat {
        let columns = columnCount(available: available, minWidth: minWidth, spacing: spacing)
        return (available - spacing * CGFloat(columns - 1)) / CGFloat(columns)
    }

    /// Item width for a horizontal row `rowWidth` wide with `edgePadding` on each side. Phones keep
    /// `compactWidth` so the next item peeks in; wide windows get a column width, so a page of
    /// items fills the row edge to edge.
    public static func rowItemWidth(rowWidth: CGFloat, compactWidth: CGFloat, minWidth: CGFloat, edgePadding: CGFloat, spacing: CGFloat) -> CGFloat {
        if rowWidth < wideLayoutMinWidth { return compactWidth }
        return adaptiveColumnWidth(available: rowWidth - edgePadding * 2, minWidth: minWidth, spacing: spacing)
    }
}
