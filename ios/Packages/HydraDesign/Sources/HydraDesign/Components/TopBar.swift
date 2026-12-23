import SwiftUI

public enum HydraTopBar {
    public static let avatarSize: CGFloat = 40
    public static let avatarCornerRadius: CGFloat = 8
    public static let avatarTarget: CGFloat = 48
    public static let avatarTargetCornerRadius: CGFloat = 12
    public static let buttonSize: CGFloat = 44
    public static let iconSize: CGFloat = 24
    public static let logoSize = CGSize(width: 34, height: 30)
}

public struct HydraTopBarLogo: ToolbarContent {
    private let label: String?

    public init(label: String?) {
        self.label = label
    }

    public var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            HydraCreatureShape()
                .fill(HydraColors.muted)
                .frame(width: HydraTopBar.logoSize.width, height: HydraTopBar.logoSize.height)
                .accessibilityElement()
                .accessibilityLabel(label ?? "")
                .accessibilityAddTraits(.isImage)
                .accessibilityHidden(label == nil)
        }
        .sharedBackgroundVisibility(.hidden)
    }
}

public struct HydraTopBarButton: View {
    private let title: String
    private let systemImage: String
    private let badge: Int
    private let action: () -> Void

    public init(_ title: String, systemImage: String, badge: Int = 0, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.badge = badge
        self.action = action
    }

    public var body: some View {
        let inset = (HydraTopBar.buttonSize - HydraTopBar.iconSize) / 2
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .medium))
                .imageScale(.large)
                .foregroundStyle(HydraColors.muted)
                .frame(width: HydraTopBar.iconSize, height: HydraTopBar.iconSize)
                .frame(width: HydraTopBar.buttonSize, height: HydraTopBar.buttonSize)
                .hydraGlass(in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityShowsLargeContentViewer {
            Label(title, systemImage: systemImage)
        }
        .overlay(alignment: .topTrailing) {
            if badge > 0 {
                CountBadge(min(badge, CountBadge.max))
                    .fixedSize()
                    .offset(x: 6 - inset, y: inset - 6)
                    .allowsHitTesting(false)
            }
        }
    }
}
