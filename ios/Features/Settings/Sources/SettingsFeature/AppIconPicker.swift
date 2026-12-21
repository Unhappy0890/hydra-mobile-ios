import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

struct AppIconGrid: View {
    let current: AppIcon
    let cloudMember: Bool
    let badges: Set<String>
    let onPick: (AppIcon) -> Void
    let onLockedTap: (AppIcon) -> Void

    @Environment(\.toast) private var toast

    private static let columns = 4

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: Self.columns), spacing: 0) {
            ForEach(AppIcon.allCases, id: \.self) { icon in
                let lock = lock(for: icon)
                AppIconCell(icon: icon, selected: icon == current, lock: lock) {
                    if let lock {
                        onLockedTap(icon)
                        toast(Toast(lock.reason))
                    } else {
                        onPick(icon)
                    }
                }
            }
        }
        #if DEBUG
        .task {
            guard DebugOpen.take("settings.lockedIcon"), let icon = AppIcon.allCases.first(where: { lock(for: $0) != nil }),
                  let lock = lock(for: icon) else { return }
            onLockedTap(icon)
            toast(Toast(lock.reason))
        }
        #endif
    }

    private func lock(for icon: AppIcon) -> AppIconLock? {
        icon.isAvailable(cloudMember: cloudMember, badges: badges) ? nil : icon.lock
    }
}

struct AppIconLock: Equatable {
    let colors: [Gradient.Stop]
    let glyph: HydraIcon
    let tint: Color
    let reason: String

    static let cloud = AppIconLock(
        colors: [.init(color: HydraColors.cloudStart, location: 0), .init(color: HydraColors.cloudEnd, location: 1)],
        glyph: .lock, tint: .white, reason: String(localized: "Available to Cloud members", bundle: #bundle)
    )
    static let neo = AppIconLock(
        colors: [
            .init(color: HydraColors.muted, location: 0),
            .init(color: HydraColors.neoBadgeMid, location: 0.55),
            .init(color: HydraColors.body, location: 1),
        ],
        glyph: .award, tint: HydraColors.background, reason: String(localized: "For players with the Neo tester badge", bundle: #bundle)
    )
    static let recap = AppIconLock(
        colors: [.init(color: HydraColors.recapStart, location: 0), .init(color: HydraColors.recapEnd, location: 1)],
        glyph: .award, tint: .white, reason: String(localized: "For players with the Recap 2026 badge", bundle: #bundle)
    )
}

extension AppIcon {
    var lock: AppIconLock? {
        switch self {
        case .default, .hydra, .graphite, .bone, .christmas: nil
        case .cloud, .cloudTeal, .cloudDesktop: .cloud
        case .neo: .neo
        case .recap2026: .recap
        }
    }

    var label: String {
        switch self {
        case .default: String(localized: "Default", bundle: #bundle)
        case .hydra: String(localized: "Hydra", bundle: #bundle)
        case .graphite: String(localized: "Graphite", bundle: #bundle)
        case .bone: String(localized: "Bone", bundle: #bundle)
        case .christmas: String(localized: "Christmas", bundle: #bundle)
        case .cloud: String(localized: "Cloud", bundle: #bundle)
        case .cloudTeal: String(localized: "Cloud teal", bundle: #bundle)
        case .cloudDesktop: String(localized: "Cloud Desktop", bundle: #bundle)
        case .neo: String(localized: "Neo", bundle: #bundle)
        case .recap2026: String(localized: "Recap 2026", bundle: #bundle)
        }
    }

    func accessibilityDescription(selected: Bool, lock: AppIconLock?) -> String {
        if let lock { return String(localized: "\(label), locked, \(lock.reason)", bundle: #bundle) }
        return selected ? String(localized: "\(label), selected", bundle: #bundle) : label
    }
}

private struct AppIconCell: View {
    let icon: AppIcon
    let selected: Bool
    let lock: AppIconLock?
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hops = 0
    @State private var shakes = 0

    private static let iconSize: CGFloat = 54
    private static let ringGap: CGFloat = 3
    private static let ringWidth: CGFloat = 2.5
    private static let ringStartScale = 0.85
    private static let ringDamping = 0.45
    private static let ringStiffness = 400.0
    private static let dimDuration = 0.3
    private static let lockedDesaturation = 0.85
    private static let lockedDarkening = 0.55

    var body: some View {
        Button {
            if !reduceMotion {
                if lock == nil { hops += 1 } else { shakes += 1 }
            }
            action()
        } label: {
            VStack(spacing: 10) {
                artwork
                Text(icon.label)
                    .font(HydraFont.labelMedium)
                    .fontWeight(selected ? .semibold : .medium)
                    .foregroundStyle(lock != nil ? HydraColors.disabled : selected ? HydraColors.muted : HydraColors.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .contentShape(.rect(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(icon.accessibilityDescription(selected: selected, lock: lock))
        .accessibilityAddTraits(.isButton)
    }

    private static let ringSpring = Animation.interpolatingSpring(
        stiffness: ringStiffness,
        damping: 2 * ringDamping * ringStiffness.squareRoot()
    )

    private var artwork: some View {
        Image(icon.rawValue, bundle: .module)
            .resizable()
            .saturation(lock == nil ? 1 : 1 - Self.lockedDesaturation)
            .opacity(lock == nil ? 1 : 1 - Self.lockedDarkening)
            .animation(reduceMotion ? nil : .easeInOut(duration: Self.dimDuration), value: lock == nil)
            .clipShape(.circle)
            .keyframeAnimator(initialValue: Hop(), trigger: hops) { content, hop in
                content
                    .scaleEffect(x: hop.scaleX, y: hop.scaleY)
                    .offset(y: hop.offsetY)
            } keyframes: { _ in
                KeyframeTrack(\.scaleX) { Hop.steps([1.06, 0.96, 1.03, 1]) }
                KeyframeTrack(\.scaleY) { Hop.steps([0.86, 1.08, 0.97, 1]) }
                KeyframeTrack(\.offsetY) { Hop.steps([4, -12, 0, 0]) }
            }
            .frame(width: Self.iconSize, height: Self.iconSize)
            .background {
                Circle()
                    .stroke(HydraColors.muted, lineWidth: Self.ringWidth)
                    .frame(width: Self.iconSize + 2 * Self.ringGap + Self.ringWidth, height: Self.iconSize + 2 * Self.ringGap + Self.ringWidth)
                    .scaleEffect(selected ? 1 : Self.ringStartScale)
                    .opacity(selected ? 1 : 0)
                    .animation(reduceMotion ? nil : Self.ringSpring, value: selected)
            }
            .overlay(alignment: .topTrailing) {
                if let lock { LockBadge(lock: lock).offset(x: 6, y: -6) }
            }
            .keyframeAnimator(initialValue: Shake(), trigger: shakes) { content, shake in
                content
                    .rotationEffect(.degrees(shake.angle))
                    .offset(x: shake.offsetX)
            } keyframes: { _ in
                KeyframeTrack(\.offsetX) { Shake.steps([-6, 5, -3, 2, 0]) }
                KeyframeTrack(\.angle) { Shake.steps([-4, 3, 0, 0, 0]) }
            }
    }
}

private struct Hop {
    var scaleX = 1.0
    var scaleY = 1.0
    var offsetY = 0.0

    private static let duration = 0.62
    private static let marks = [0, 0.25, 0.55, 0.8, 1]
    private static let durations = zip(marks, marks.dropFirst()).map { (start, end) in (end - start) * duration }
    private static let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.34, y: 1.56), endControlPoint: UnitPoint(x: 0.64, y: 1))

    @KeyframeTrackContentBuilder<Double>
    static func steps(_ values: [Double]) -> some KeyframeTrackContent<Double> {
        for (value, duration) in zip(values, durations) {
            LinearKeyframe(value, duration: duration, timingCurve: curve)
        }
    }
}

private struct Shake {
    var offsetX = 0.0
    var angle = 0.0

    private static let duration = 0.45
    private static let stepCount = 5
    private static let curve = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.4, y: 0), endControlPoint: UnitPoint(x: 0.2, y: 1))

    @KeyframeTrackContentBuilder<Double>
    static func steps(_ values: [Double]) -> some KeyframeTrackContent<Double> {
        for value in values {
            LinearKeyframe(value, duration: duration / Double(stepCount), timingCurve: curve)
        }
    }
}

private struct LockBadge: View {
    let lock: AppIconLock

    var body: some View {
        Circle()
            .fill(LinearGradient(stops: lock.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .padding(2)
            .background(HydraColors.surfaceLow, in: .circle)
            .frame(width: 24, height: 24)
            .overlay {
                HydraIconImage(lock.glyph, size: 12)
                    .foregroundStyle(lock.tint)
            }
    }
}

#Preview("Cloud member, every badge") {
    GridPreview(cloudMember: true, badges: ["TESTER_NEO", "HYDRA_2026_RECAP"])
}

#Preview("Free account, no badges") {
    GridPreview(cloudMember: false, badges: [])
}

private struct GridPreview: View {
    let cloudMember: Bool
    let badges: Set<String>
    @State private var current = AppIcon.default

    var body: some View {
        List {
            AppIconGrid(current: current, cloudMember: cloudMember, badges: badges, onPick: { current = $0 }, onLockedTap: { _ in })
                .listRowBackground(HydraColors.surfaceLow)
        }
        .scrollContentBackground(.hidden)
        .background(HydraColors.background)
        .preferredColorScheme(.dark)
    }
}
