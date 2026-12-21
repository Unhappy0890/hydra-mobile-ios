import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Entry point the app target routes to. Keep this initializer's signature: `ios/App` calls it.
public struct BlockedUsersScreen: View {
    @State private var model: BlockedUsersViewModel

    public init(dependencies: HydraDependencies) {
        var settings = dependencies.settings
        #if DEBUG
        settings = DebugSettingsRepository.wrap(settings)
        #endif
        _model = State(initialValue: BlockedUsersViewModel(settingsRepository: settings))
    }

    public var body: some View {
        BlockedUsersContent(model: model)
            .task { await model.start() }
    }
}

struct BlockedUsersContent: View {
    let model: BlockedUsersViewModel
    @Environment(\.toast) private var toast
    @Environment(\.navigate) private var navigate
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView().tint(HydraColors.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .error:
                EmptyState(
                    icon: .info, title: String(localized: "Couldn't load blocked users", bundle: #bundle), message: String(localized: "Check your connection and try again.", bundle: #bundle)
                ) {
                    Button { Task { await model.load() } } label: { Label(String(localized: "Retry", bundle: #bundle), hydraIcon: .sync) }
                        .hydraButton(.outline)
                }
            case let .success(users, unblocking):
                if users.isEmpty {
                    EmptyState(
                        icon: .ban, title: String(localized: "No blocked users", bundle: #bundle),
                        message: String(localized: "People you block show up here, and you can unblock them at any time.", bundle: #bundle)
                    )
                } else {
                    List(users, id: \.user.id) { blocked in
                        row(blocked, unblocking: unblocking.contains(blocked.user.id))
                            .listRowBackground(HydraColors.background)
                            .listRowSeparator(.hidden)
                    }
                    .settingsListStyle()
                    .listStyle(.plain)
                }
            }
        }
        .background(HydraColors.background)
        .navigationTitle(String(localized: "Blocked users", bundle: #bundle))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            for await event in model.events() {
                toast(Toast(event.message, style: event == .unblockFailed ? .failure : .success))
            }
        }
    }

    private func row(_ blocked: BlockedUser, unblocking: Bool) -> some View {
        let user = blocked.user
        // At the accessibility sizes "Unblock" moves under the name, so neither breaks mid-word.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            Button {
                navigate(.profile(
                    userId: user.id, displayName: user.displayName, avatarURL: user.avatarUrl.flatMap(URL.init(string:)),
                    isCloudSubscriber: user.isCloudSubscriber
                ))
            } label: {
                HStack(spacing: 14) {
                    UserAvatar(user: user, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(user.displayName)
                            .font(HydraFont.bodyLarge)
                            .foregroundStyle(HydraColors.muted)
                            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                        if blocked.blockedAt > 0 {
                            Text("Blocked on \(Date(timeIntervalSince1970: TimeInterval(blocked.blockedAt) / 1000).formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(DeviceLocale.current)))", bundle: #bundle)
                                .font(HydraFont.bodySmall)
                                .foregroundStyle(HydraColors.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button(String(localized: "Unblock", bundle: #bundle)) { Task { await model.unblock(blocked) } }
                .hydraButton(.outline, size: .regular)
                .disabled(unblocking)
        }
    }
}

#Preview("Blocked users") {
    NavigationStack { BlockedUsersScreen(dependencies: .fake()) }.preferredColorScheme(.dark)
}

private struct EmptyBlockedPreview: View {
    @State private var model = BlockedUsersViewModel(settingsRepository: FakeSettingsRepository(blockedUsers: []))

    var body: some View {
        NavigationStack { BlockedUsersContent(model: model).task { await model.start() } }
            .preferredColorScheme(.dark)
    }
}

#Preview("Empty") { EmptyBlockedPreview() }
