import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Offers a received Hydra Cloud gift wherever the person is in the app. Android's `CloudGiftPrompt`.
@MainActor @Observable
final class CloudGiftPromptViewModel {
    private(set) var gift: CloudGift?
    private(set) var accepting = false
    let events: AsyncStream<CloudGiftEvent>

    private let cloud: any CloudRepository
    private let notifications: any NotificationsRepository
    private let session: any SessionRepository
    private let openGifts: OpenCloudGifts
    private let eventSink: AsyncStream<CloudGiftEvent>.Continuation
    private var signedIn: Bool
    private var dismissed: Set<String> = []
    private var checking: Task<Void, Never>?
    private var isChecking = false
    private var checkAgain = false

    init(
        cloud: any CloudRepository,
        notifications: any NotificationsRepository,
        session: any SessionRepository,
        openGifts: OpenCloudGifts = .shared
    ) {
        self.cloud = cloud
        self.notifications = notifications
        self.session = session
        self.openGifts = openGifts
        signedIn = session.currentSignedIn
        (events, eventSink) = AsyncStream.makeStream()
    }

    func start() async {
        let token = openGifts.observe { [weak self] open in self?.gifts(opened: open) }
        defer {
            openGifts.stopObserving(token)
            checking?.cancel()
        }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [session] in
                for await signed in session.signedIn {
                    await self.setSignedIn(signed)
                }
            }
            group.addTask { [notifications] in
                for await _ in notifications.changes() {
                    await self.check()
                }
            }
        }
    }

    private func setSignedIn(_ signed: Bool) {
        signedIn = signed
        if signed {
            check()
        } else {
            checking?.cancel()
            isChecking = false
            gift = nil
            dismissed.removeAll()
        }
    }

    private func gifts(opened open: Set<String>) {
        dismissed.formUnion(open)
        if let id = gift?.id, open.contains(id) { gift = nil }
    }

    /// Looks for a received gift that still waits for an answer. A check that comes in while one
    /// runs is repeated once the first finishes.
    func check() {
        guard signedIn, gift == nil else { return }
        if isChecking {
            checkAgain = true
            return
        }
        checkAgain = false
        isChecking = true
        checking = Task { [weak self] in
            guard let self else { return }
            await findGift()
            isChecking = false
            if checkAgain { check() }
        }
    }

    private func findGift() async {
        let page = try? await notifications.page(skip: 0)
        var seen: Set<String> = []
        let ids = (page?.notifications ?? []).compactMap { notification -> String? in
            guard case let .cloudGiftReceived(_, _, giftId?) = notification.kind else { return nil }
            return seen.insert(giftId).inserted && !dismissed.contains(giftId) ? giftId : nil
        }
        for id in ids {
            guard !Task.isCancelled else { return }
            let found = try? await cloud.gift(giftId: id)
            if let found, !found.pendingAcceptance { dismissed.insert(id) }
            if let found, found.pendingAcceptance, !dismissed.contains(found.id) {
                gift = found
                return
            }
        }
        gift = nil
    }

    func dismiss() {
        if let gift { dismissed.insert(gift.id) }
        gift = nil
    }

    func accept() {
        guard let gift, !accepting else { return }
        accepting = true
        Task { [weak self] in
            guard let self else { return }
            let accepted = (try? await cloud.acceptGift(giftId: gift.id)) ?? false
            accepting = false
            if accepted {
                dismissed.insert(gift.id)
                self.gift = nil
            }
            eventSink.yield(accepted ? .accepted : .acceptFailed)
        }
    }
}

private struct CloudGiftPromptModifier: ViewModifier {
    @State private var model: CloudGiftPromptViewModel
    @Environment(\.toast) private var toast
    @Environment(\.navigate) private var navigate
    @Environment(\.scenePhase) private var scenePhase

    init(dependencies: HydraDependencies) {
        _model = State(initialValue: CloudGiftPromptViewModel(
            cloud: dependencies.cloud, notifications: dependencies.notifications, session: dependencies.session
        ))
    }

    func body(content: Content) -> some View {
        content
            .task { await model.start() }
            .task {
                for await event in model.events {
                    toast(Toast(event.message, style: event == .accepted ? .success : .failure))
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { model.check() }
            }
            .sheet(isPresented: Binding(get: { model.gift != nil }, set: { if !$0 { model.dismiss() } })) {
                if let gift = model.gift {
                    GiftColumn(
                        gift: gift,
                        accepting: model.accepting,
                        onAccept: model.accept,
                        onLater: model.dismiss,
                        onProfileClick: { buyer in
                            model.dismiss()
                            navigate(.profile(
                                userId: buyer.id, displayName: buyer.displayName,
                                avatarURL: buyer.avatarUrl.flatMap { URL(string: $0) },
                                isCloudSubscriber: buyer.isCloudSubscriber
                            ))
                        }
                    )
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(HydraColors.background)
                }
            }
    }
}

extension View {
    /// Offers a received Hydra Cloud gift as a sheet over whatever is on screen. Attach once, at the
    /// app root, inside the environment that provides `navigate` and `toast`.
    public func cloudGiftPrompt(dependencies: HydraDependencies) -> some View {
        modifier(CloudGiftPromptModifier(dependencies: dependencies))
    }
}
