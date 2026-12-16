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
            SheetTitle("Sort").padding(.top, 20)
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
            Spacer(minLength: 0)
        }
        .background(HydraColors.background)
        .presentationDetents([.height(520)])
        .presentationDragIndicator(.visible)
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
            SheetTitle("Release year") {
                if selected != nil {
                    Button("Clear (1)") {
                        range = minYear...maxYear
                        onChange(nil)
                    }
                    .hydraButton(.text(), size: .regular)
                }
            }
            .padding(.top, 20)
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
            Button("Done") {
                apply()
                dismiss()
            }
            .hydraButton(.primary)
            .frame(maxWidth: .infinity)
            .padding(16)
            Spacer(minLength: 0)
        }
        .background(HydraColors.background)
        .presentationDetents([.height(300)])
        .presentationDragIndicator(.visible)
    }
}

/// A two-thumb slider in whole years; SwiftUI has no range slider. `onCommit` runs when a drag ends.
private struct YearRangeSlider: View {
    @Binding var range: ClosedRange<Int>
    let bounds: ClosedRange<Int>
    let onCommit: () -> Void

    private let thumb: CGFloat = 28

    var body: some View {
        GeometryReader { proxy in
            let span = max(proxy.size.width - thumb, 1)
            let steps = CGFloat(bounds.upperBound - bounds.lowerBound)
            let low = CGFloat(range.lowerBound - bounds.lowerBound) / steps * span
            let high = CGFloat(range.upperBound - bounds.lowerBound) / steps * span
            ZStack(alignment: .leading) {
                Capsule().fill(HydraColors.track).frame(height: 4).padding(.horizontal, thumb / 2)
                Capsule().fill(HydraColors.muted)
                    .frame(width: max(high - low, 0), height: 4)
                    .offset(x: low + thumb / 2)
                handle(at: low, label: "Earliest year", value: range.lowerBound) { year in
                    range = min(year, range.upperBound)...range.upperBound
                } year: { x in year(at: x, span: span) }
                handle(at: high, label: "Latest year", value: range.upperBound) { year in
                    range = range.lowerBound...max(year, range.lowerBound)
                } year: { x in year(at: x, span: span) }
            }
            .frame(height: thumb)
            .coordinateSpace(name: "track")
        }
        .frame(height: thumb)
    }

    private func year(at x: CGFloat, span: CGFloat) -> Int {
        let fraction = min(max(x / span, 0), 1)
        return bounds.lowerBound + Int((fraction * CGFloat(bounds.upperBound - bounds.lowerBound)).rounded())
    }

    private func handle(
        at x: CGFloat, label: String, value: Int,
        set: @escaping (Int) -> Void, year: @escaping (CGFloat) -> Int
    ) -> some View {
        Circle()
            .fill(HydraColors.muted)
            .frame(width: thumb, height: thumb)
            .offset(x: x)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("track"))
                    .onChanged { drag in set(year(drag.location.x - thumb / 2)) }
                    .onEnded { _ in onCommit() }
            )
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(String(value))
            .accessibilityAdjustableAction { direction in
                set(min(max(value + (direction == .increment ? 1 : -1), bounds.lowerBound), bounds.upperBound))
                onCommit()
            }
    }
}
