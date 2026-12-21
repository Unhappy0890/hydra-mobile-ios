import SwiftUI

/// Android's `OfflineBanner`: while there's no connection and screens show saved data, a small
/// glass capsule floats above the tab bar. VoiceOver announces it when it appears.
///
/// Place it in the app shell, e.g. `.overlay(alignment: .bottom) { OfflineBanner(isVisible: offline).padding(.bottom, 64) }`,
/// or pass `glass: false` inside `tabViewBottomAccessory`, which draws its own glass.
public struct OfflineBanner: View {
    public static let message = String(localized: "You're offline · showing saved data", bundle: #bundle)

    private let isVisible: Bool
    private let glass: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isVisible: Bool, glass: Bool = true) {
        self.isVisible = isVisible
        self.glass = glass
    }

    public var body: some View {
        ZStack {
            if isVisible {
                content
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : HydraMotion.standard, value: isVisible)
        .onChange(of: isVisible) { _, visible in
            if visible { AccessibilityNotification.Announcement(Self.message).post() }
        }
    }

    @ViewBuilder
    private var content: some View {
        let label = HStack(spacing: 8) {
            Image(systemName: "wifi.slash")
                .imageScale(.small)
                .foregroundStyle(HydraColors.secondary)
            Text(Self.message)
                .font(HydraFont.labelMedium)
                .foregroundStyle(HydraColors.body)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)

        if glass {
            label.hydraGlass(in: Capsule(), interactive: false)
        } else {
            label
        }
    }
}

#Preview("Offline banner") {
    @Previewable @State var offline = true
    VStack {
        Spacer()
        Button(offline ? "Go online" : "Go offline") { offline.toggle() }.hydraButton(.outline, size: .regular)
        Spacer()
        OfflineBanner(isVisible: offline)
    }
    .hydraPreviewBackground()
}
