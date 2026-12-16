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
    /// The last accept failed. The prompt says so itself: a toast would sit under the sheet.
    private(set) var acceptFailed = false

    private let cloud: any CloudRepository
    private let notifications: any NotificationsRepository
    private let session: any SessionRepository
    private let openGifts: OpenCloudGifts
    private let eventQueue = EventQueue<CloudGiftEvent>()
    private var signedIn: Bool
    private var dismissed: Set<String> = []
    private var checking: Task<Void, Never>?
    private var isChecking = false
    private var checkAgain = false
    /// Bumped by every check and by signing out, so a check that was overtaken can't write.
    private var checkGeneration = 0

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
    }

    /// "Hydra Cloud is active. Enjoy!" and friends, for the app's toast.
    func events() -> AsyncStream<CloudGiftEvent> { eventQueue.stream() }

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
            checkGeneration += 1
            isChecking = false
            checkAgain = false
            show(nil)
            dismissed.removeAll()
        }
    }

    private func gifts(opened open: Set<String>) {
        dismissed.formUnion(open)
        if let id = gift?.id, open.contains(id) { show(nil) }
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
        checkGeneration += 1
        let generation = checkGeneration
        checking = Task { [weak self] in
            guard let self else { return }
            let found = await findGift(generation)
            guard generation == checkGeneration else { return }
            isChecking = false
            if !Task.isCancelled { show(found) }
            if checkAgain { check() }
        }
    }

    /// Android's check: the first page of notifications, its gift ids (each once, the dismissed
    /// ones skipped), and the first of those gifts still waiting. Errors count as nothing found.
    private func findGift(_ generation: Int) async -> CloudGift? {
        let page = try? await notifications.page(skip: 0)
        var seen: Set<String> = []
        let ids = (page?.notifications ?? []).compactMap { notification -> String? in
            guard case let .cloudGiftReceived(_, _, giftId?) = notification.kind else { return nil }
            return seen.insert(giftId).inserted ? giftId : nil
        }
        for id in ids where !dismissed.contains(id) {
            let found = try? await cloud.gift(giftId: id)
            // Signed out, or overtaken, while this was loading: what it found is stale.
            guard generation == checkGeneration, !Task.isCancelled else { return nil }
            guard let found else { continue }
            if !found.pendingAcceptance { dismissed.insert(id) }
            if found.pendingAcceptance, !dismissed.contains(found.id) { return found }
        }
        return nil
    }

    private func show(_ next: CloudGift?) {
        if next?.id != gift?.id { acceptFailed = false }
        gift = next
    }

    func dismiss() {
        if let gift { dismissed.insert(gift.id) }
        show(nil)
    }

    func accept() {
        guard let gift, !accepting else { return }
        accepting = true
        acceptFailed = false
        Task { [weak self, cloud] in
            let accepted = (try? await cloud.acceptGift(giftId: gift.id)) ?? false
            guard let self else { return }
            accepting = false
            if accepted {
                dismissed.insert(gift.id)
                if self.gift?.id == gift.id { show(nil) }
            } else {
                acceptFailed = true
            }
            eventQueue.send(accepted ? .accepted : .acceptFailed)
        }
    }

    #if DEBUG
    /// `-HydraOpen cloud.giftPrompt[Failed]`: the fake notifications carry no gift, so offer one.
    func debugOffer(giftId: String, failed: Bool) async {
        // After the launch check, which finds nothing in the fake notifications and would hide it.
        try? await Task.sleep(for: .seconds(1))
        guard let found = try? await cloud.gift(giftId: giftId) else { return }
        show(found)
        acceptFailed = failed
    }
    #endif
}

extension CloudGift: @retroactive Identifiable {}

private struct CloudGiftPromptModifier: ViewModifier {
    @State private var model: CloudGiftPromptViewModel
    @State private var wentToBackground = false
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
                // A failed accept shows in the prompt, which covers where the toast would be.
                for await event in model.events() where event == .accepted {
                    toast(Toast(event.message, style: .success))
                }
            }
            // Android's `LifecycleStartEffect`: the app coming back to the foreground, not the
            // brief inactive moments (Control Centre, the app switcher) iOS also reports.
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: wentToBackground = true
                case .active:
                    if wentToBackground {
                        wentToBackground = false
                        model.check()
                    }
                default: break
                }
            }
            // By item, so the gift stays on the sheet while it slides away after an accept.
            .sheet(item: Binding(get: { model.gift }, set: { if $0 == nil { model.dismiss() } })) { gift in
                GiftPromptSheet(model: model, gift: gift) { buyer in
                    model.dismiss()
                    navigate(.profile(
                        userId: buyer.id, displayName: buyer.displayName,
                        avatarURL: buyer.avatarUrl.flatMap { URL(string: $0) },
                        isCloudSubscriber: buyer.isCloudSubscriber
                    ))
                }
            }
            #if DEBUG
            .task {
                if DebugOpen.take("cloud.giftPrompt") { await model.debugOffer(giftId: "gift-1", failed: false) }
                if DebugOpen.take("cloud.giftPromptFailed") { await model.debugOffer(giftId: "gift-1", failed: true) }
            }
            #endif
    }
}

/// Android's gift dialog as a sheet sized to the gift, so it reads as a question over the screen
/// rather than a page; it grows to full height (and scrolls) only when the text is very large.
private struct GiftPromptSheet: View {
    let model: CloudGiftPromptViewModel
    let gift: CloudGift
    let onProfileClick: (UserSummary) -> Void
    @State private var height: CGFloat = 0

    var body: some View {
        ScrollView {
            GiftColumn(
                gift: gift,
                accepting: model.accepting,
                failure: model.acceptFailed ? CloudGiftEvent.acceptFailed.message : nil,
                onAccept: model.accept,
                onLater: model.dismiss,
                onProfileClick: onProfileClick
            )
            .padding(.top, 12)
            .padding(.bottom, 8)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents(height > 0 ? [.height(height)] : [.medium])
        .presentationDragIndicator(.visible)
    }
}

extension View {
    /// Offers a received Hydra Cloud gift as a sheet over whatever is on screen. Attach once, at the
    /// app root, inside the environment that provides `navigate` and `toast`.
    public func cloudGiftPrompt(dependencies: HydraDependencies) -> some View {
        modifier(CloudGiftPromptModifier(dependencies: dependencies))
    }
}
