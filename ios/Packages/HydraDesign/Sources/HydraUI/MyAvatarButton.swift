import SwiftUI
import HydraDesign
import HydraModel

public struct MyAvatarToolbarItem: ToolbarContent {
    private let me: UserSummary
    @Environment(\.navigate) private var navigate

    public init(_ me: UserSummary) {
        self.me = me
    }

    public var body: some ToolbarContent {
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                navigate(.profile(
                    userId: me.id,
                    displayName: me.displayName,
                    avatarURL: me.avatarUrl.flatMap(URL.init(string:)),
                    isCloudSubscriber: me.isCloudSubscriber
                ))
            } label: {
                UserAvatar(user: me, size: HydraTopBar.avatarSize, cornerRadius: HydraTopBar.avatarCornerRadius)
                    .frame(width: HydraTopBar.avatarTarget, height: HydraTopBar.avatarTarget)
                    .contentShape(.rect(cornerRadius: HydraTopBar.avatarTargetCornerRadius))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Your profile", bundle: #bundle))
        }
        .sharedBackgroundVisibility(.hidden)
    }
}
