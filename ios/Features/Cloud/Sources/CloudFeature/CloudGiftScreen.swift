import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// A received Hydra Cloud gift, to accept or leave for later. Android's `CloudGiftScreen`.
public struct CloudGiftScreen: View {
    @State private var model: CloudGiftViewModel

    public init(giftId: String, dependencies: HydraDependencies) {
        var cloud = dependencies.cloud
        #if DEBUG
        cloud = DebugCloudRepository.wrap(cloud)
        #endif
        _model = State(initialValue: CloudGiftViewModel(giftId: giftId, repository: cloud))
    }

    public var body: some View {
        CloudGiftContent(model: model)
            .task { await model.start() }
            .onAppear { model.opened() }
            .onDisappear { model.closed() }
    }
}

private struct CloudGiftContent: View {
    let model: CloudGiftViewModel
    @Environment(\.toast) private var toast
    @Environment(\.dismiss) private var dismiss
    @Environment(\.navigate) private var navigate

    var body: some View {
        Group {
            switch model.state.gift {
            case .loading: GiftPlaceholder()
            case .failed:
                CloudLoadFailed(title: String(localized: "Couldn't load this gift", bundle: #bundle)) { Task { await model.load() } }
            case let .ready(gift):
                // Centred while it fits (Android's `heightIn(min = maxHeight)`), scrolling once
                // large text makes it taller than the screen.
                ScrollView {
                    GiftColumn(
                        gift: gift, accepting: model.state.accepting, onAccept: model.accept,
                        onLater: { dismiss() }, onProfileClick: openProfile
                    )
                }
                .defaultScrollAnchor(.center, for: .alignment)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .navigationTitle(String(localized: "Hydra Cloud", bundle: #bundle))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            for await event in model.events() {
                toast(Toast(event.message, style: event == .accepted ? .success : .failure))
                if event == .accepted { dismiss() }
            }
        }
    }

    private func openProfile(_ buyer: UserSummary) {
        navigate(.profile(
            userId: buyer.id, displayName: buyer.displayName,
            avatarURL: buyer.avatarUrl.flatMap { URL(string: $0) }, isCloudSubscriber: buyer.isCloudSubscriber
        ))
    }
}

private struct GiftPlaceholder: View {
    var body: some View {
        VStack(spacing: 24) {
            CloudSkeleton(height: 96).frame(width: 96)
            CloudSkeleton(height: 28).containerRelativeFrame(.horizontal) { width, _ in width * 0.7 }
            CloudSkeleton(height: 96)
            CloudSkeleton(height: 48)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxHeight: .infinity)
    }
}

/// The gift itself, shared by the screen and the prompt.
struct GiftColumn: View {
    let gift: CloudGift
    let accepting: Bool
    /// Shown under the buttons; the prompt uses it because its sheet covers the toast.
    var failure: String?
    let onAccept: () -> Void
    let onLater: () -> Void
    let onProfileClick: (UserSummary) -> Void

    var body: some View {
        VStack(spacing: 24) {
            CloudLogoTile(subscribed: true, size: 96)
            Text(CloudFormat.giftTitle(months: gift.months))
                .font(HydraFont.titleLarge.bold())
                .foregroundStyle(HydraColors.muted)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if let html = gift.messageHtml {
                HydraCard(padding: 16) {
                    Text("“" + String(AttributedString.fromHtml(html).trimmingWhitespace().characters) + "”")
                        .font(HydraFont.body)
                        .foregroundStyle(HydraColors.body)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            if let buyer = gift.buyer {
                Button { onProfileClick(buyer) } label: {
                    HStack(spacing: 8) {
                        UserAvatar(user: buyer, size: 40)
                        Text(buyer.displayName).font(HydraFont.body.bold()).foregroundStyle(HydraColors.body)
                    }
                    .padding(4)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            if gift.pendingAcceptance {
                VStack(spacing: 8) {
                    Button(action: onAccept) { Text("Accept gift", bundle: #bundle).frame(maxWidth: .infinity) }
                        .hydraButton(.primary)
                        .disabled(accepting)
                    Button(action: onLater) { Text("Decide later", bundle: #bundle).frame(maxWidth: .infinity) }
                        .hydraButton(.outline)
                    if let failure {
                        Text(failure)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.errorText)
                            .multilineTextAlignment(.center)
                            .padding(.top, 4)
                            .onAppear { AccessibilityNotification.Announcement(failure).post() }
                    }
                }
            } else {
                Text("This gift has already been handled.", bundle: #bundle)
                    .font(HydraFont.body)
                    .foregroundStyle(HydraColors.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
    }
}

#Preview("Gift") {
    NavigationStack { CloudGiftScreen(giftId: "gift-1", dependencies: .fake()) }
        .preferredColorScheme(.dark)
}
