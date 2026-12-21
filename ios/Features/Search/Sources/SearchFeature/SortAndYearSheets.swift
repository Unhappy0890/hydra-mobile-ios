import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

struct SortSheet: View {
    let selected: CatalogueSort
    let onSelect: (CatalogueSort) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(String(localized: "Sort", bundle: #bundle))
            ForEach(CatalogueSort.allCases, id: \.self) { sort in
                let isSelected = sort == selected
                Button {
                    onSelect(sort)
                    dismiss()
                } label: {
                    HStack {
                        Text(sort.label)
                            .font(HydraFont.bodyLarge)
                            .foregroundStyle(isSelected ? HydraColors.muted : HydraColors.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if isSelected {
                            HydraIconImage(.check, size: 20).foregroundStyle(HydraColors.muted).accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 24)
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(.bottom, 16)
        .fittedSheet()
        .background(HydraColors.background)
    }
}

struct ReleaseYearSheet: View {
    let selected: ClosedRange<Int>?
    let onChange: (ClosedRange<Int>?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var range: ClosedRange<Int>

    private let minYear = CatalogueFilters.minReleaseYear
    private let maxYear = Calendar.current.component(.year, from: Date())

    init(selected: ClosedRange<Int>?, onChange: @escaping (ClosedRange<Int>?) -> Void) {
        self.selected = selected
        self.onChange = onChange
        let max = Calendar.current.component(.year, from: Date())
        _range = State(initialValue: selected ?? CatalogueFilters.minReleaseYear...max)
    }

    private func apply() {
        onChange(range.lowerBound <= minYear && range.upperBound >= maxYear ? nil : range)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(String(localized: "Release year", bundle: #bundle)) {
                if selected != nil {
                    Button(String(localized: "Clear (\(1))", bundle: #bundle)) {
                        range = minYear...maxYear
                        onChange(nil)
                    }
                    .hydraButton(.text(), size: .regular)
                }
            }
            HStack {
                Text(String(range.lowerBound))
                Spacer()
                Text(String(range.upperBound))
            }
            .font(HydraFont.titleMedium)
            .foregroundStyle(HydraColors.muted)
            .monospacedDigit()
            .padding(.horizontal, 24).padding(.vertical, 8)
            YearRangeSlider(range: $range, bounds: minYear...maxYear, onCommit: apply)
                .padding(.horizontal, 24)
            Button {
                apply()
                dismiss()
            } label: {
                Text("Done", bundle: #bundle).frame(maxWidth: .infinity)
            }
            .hydraButton(.primary)
            .padding(16)
        }
        .fittedSheet()
        .background(HydraColors.background)
    }
}

/// The thumb a drag on the year slider moves.
enum YearThumb { case lower, upper }

/// Material's range slider picks the thumb nearest to where the drag starts; when both sit on the
/// same year it follows the drag's direction, so two thumbs pushed together can always part.
func yearThumb(for year: Int, in range: ClosedRange<Int>, movingUp: Bool) -> YearThumb {
    if range.lowerBound == range.upperBound {
        if year != range.lowerBound { return year < range.lowerBound ? .lower : .upper }
        return movingUp ? .upper : .lower
    }
    return abs(year - range.lowerBound) <= abs(year - range.upperBound) ? .lower : .upper
}

/// A two-thumb slider in whole years; SwiftUI has no range slider. `onCommit` runs when a drag ends.
private struct YearRangeSlider: View {
    @Binding var range: ClosedRange<Int>
    let bounds: ClosedRange<Int>
    let onCommit: () -> Void

    @ScaledMetric private var thumb: CGFloat = 28
    @State private var dragging: YearThumb?

    var body: some View {
        GeometryReader { proxy in
            let span = max(proxy.size.width - thumb, 1)
            let steps = CGFloat(max(bounds.upperBound - bounds.lowerBound, 1))
            let low = CGFloat(range.lowerBound - bounds.lowerBound) / steps * span
            let high = CGFloat(range.upperBound - bounds.lowerBound) / steps * span
            ZStack(alignment: .leading) {
                Capsule().fill(HydraColors.track).frame(height: 4).padding(.horizontal, thumb / 2)
                Capsule().fill(HydraColors.muted)
                    .frame(width: max(high - low, 0), height: 4)
                    .offset(x: low + thumb / 2)
                handle(at: low, label: String(localized: "Earliest year", bundle: #bundle), value: range.lowerBound, thumb: .lower)
                handle(at: high, label: String(localized: "Latest year", bundle: #bundle), value: range.upperBound, thumb: .upper)
            }
            .frame(height: thumb)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        // Two thumbs on one year: wait for the drag to say which way it goes.
                        if dragging == nil, range.lowerBound == range.upperBound, drag.translation.width == 0 { return }
                        let target = dragging ?? yearThumb(
                            for: year(at: drag.startLocation.x - thumb / 2, span: span),
                            in: range,
                            movingUp: drag.translation.width >= 0
                        )
                        dragging = target
                        set(target, to: year(at: drag.location.x - thumb / 2, span: span))
                    }
                    .onEnded { _ in
                        dragging = nil
                        onCommit()
                    }
            )
        }
        .frame(height: thumb)
    }

    private func set(_ thumb: YearThumb, to year: Int) {
        switch thumb {
        case .lower: range = min(year, range.upperBound)...range.upperBound
        case .upper: range = range.lowerBound...max(year, range.lowerBound)
        }
    }

    private func year(at x: CGFloat, span: CGFloat) -> Int {
        let fraction = min(max(x / span, 0), 1)
        return bounds.lowerBound + Int((fraction * CGFloat(bounds.upperBound - bounds.lowerBound)).rounded())
    }

    private func handle(at x: CGFloat, label: String, value: Int, thumb kind: YearThumb) -> some View {
        Circle()
            .fill(HydraColors.muted)
            .frame(width: thumb, height: thumb)
            .offset(x: x)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(String(value))
            .accessibilityAdjustableAction { direction in
                let next = min(max(value + (direction == .increment ? 1 : -1), bounds.lowerBound), bounds.upperBound)
                set(kind, to: next)
                onCommit()
            }
    }
}
