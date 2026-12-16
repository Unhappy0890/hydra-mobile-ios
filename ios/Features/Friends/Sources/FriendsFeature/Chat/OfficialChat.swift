import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// Port of Android's `chat/OfficialChat.kt`: the Hydra team's read-only announcements. Its row in
// the Friends tab (`OfficialConversation`, `OfficialConversationRow`) is the Friends list's
// `RecentOfficial` / `RecentOfficialRow`.

@MainActor @Observable
final class OfficialChatViewModel {
    private(set) var thread: ChatThread

    @ObservationIgnored private let officialChat: any OfficialChatRepository
    @ObservationIgnored private var opened = false
    @ObservationIgnored private var jobs: [UUID: Task<Void, Never>] = [:]

    init(officialChat: any OfficialChatRepository) {
        self.officialChat = officialChat
        thread = officialChat.currentThread
    }

    isolated deinit {
        for job in jobs.values { job.cancel() }
    }

    /// Opens the thread the first time (Kotlin does it in `init`), then follows it.
    func start() async {
        if !opened {
            opened = true
            open()
        }
        for await thread in officialChat.thread where thread != self.thread { self.thread = thread }
    }

    func open() {
        launch { [officialChat] in try? await officialChat.open() }
    }

    func loadOlder() {
        launch { [officialChat] in try? await officialChat.loadOlder() }
    }

    func markRead() {
        officialChat.markRead()
    }

    private func launch(_ work: @escaping @MainActor () async -> Void) {
        let id = UUID()
        jobs[id] = Task { [weak self] in
            await work()
            self?.jobs[id] = nil
        }
    }
}

struct OfficialChatContent: View {
    let model: OfficialChatViewModel

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var revealed: Set<String> = []
    @State private var viewerImages: [FullscreenImage] = []
    @State private var viewerSelection: FullscreenImage.ID?
    @State private var appeared = false
    @State private var dividerSeq: Int?
    @State private var dividerPlaced = false
    @State private var position = ScrollPosition(idType: String.self)
    @State private var edges = ListEdges()
    @State private var listWidth: CGFloat = 390

    private static let name = "Hydra"

    var body: some View {
        let thread = model.thread
        let rows = chatRows(thread.messages, newMessagesFromSeq: dividerSeq)
        messages(thread: thread, rows: rows)
            .overlay(alignment: .bottomTrailing) {
                if !edges.atBottom && !thread.messages.isEmpty {
                    JumpToLatest(unseen: 0) {
                        withAnimation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion)) {
                            position.scrollTo(edge: .bottom)
                        }
                    }
                    .padding(.trailing, 16)
                    .padding(.bottom, 12)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .animation(HydraMotion.animation(HydraMotion.quick, reduceMotion: reduceMotion), value: edges.atBottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background.ignoresSafeArea())
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
            .safeAreaBar(edge: .bottom) {
                Text("Only Hydra can send messages here.")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { OfficialTitle() }
            }
            .toolbarVisibility(.hidden, for: .tabBar)
            .onAppear { appeared = true }
            .onDisappear { appeared = false }
            .onChange(of: thread.load, initial: true) { _, load in
                if !dividerPlaced && load == .loaded {
                    dividerPlaced = true
                    dividerSeq = firstUnreadSeq(thread, friendOnly: false)
                }
            }
            .onChange(
                of: OfficialReadTrigger(atBottom: edges.atBottom, visible: appeared && scenePhase == .active, latestSeq: thread.latestSeq, load: thread.load),
                initial: true
            ) { _, trigger in
                if trigger.atBottom && trigger.visible && trigger.load == .loaded { model.markRead() }
            }
            .fullscreenImageViewer(images: viewerImages, selection: $viewerSelection, closeLabel: "Close image")
    }

    @ViewBuilder
    private func messages(thread: ChatThread, rows: [ChatRow]) -> some View {
        if thread.messages.isEmpty && thread.load == .error {
            LoadFailed(onRetry: model.open)
        } else if thread.messages.isEmpty && thread.load != .loaded {
            ProgressView()
                .tint(HydraColors.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if thread.messages.isEmpty {
            OfficialEmpty()
        } else {
            ChatList(
                rows: rows,
                loadingOlder: thread.loadingOlder,
                canLoadOlder: thread.hasMoreBefore && !thread.loadingOlder,
                position: $position,
                edges: $edges,
                onLoadOlder: model.loadOlder
            ) { row in
                switch row {
                case let .day(day, _): DayDivider(day: day)
                case .newMessages: NewMessagesDivider()
                case let .message(messageRow):
                    MessageRow(
                        row: messageRow,
                        friendName: Self.name,
                        maxBubbleWidth: maxBubbleWidth(listWidth: listWidth),
                        highlight: .none,
                        canSend: false,
                        revealedImages: revealed,
                        actions: nil,
                        onLinkClick: { link in if let url = chatLinkURL(link) { openURL(url) } },
                        onRevealImage: { id in revealed.insert(id) },
                        onOpenImage: { image in
                            guard let shown = viewerImage(image, sender: Self.name, createdAt: messageRow.message.createdAt) else { return }
                            viewerImages = [shown]
                            viewerSelection = shown.id
                        }
                    )
                }
            }
        }
    }
}

private struct OfficialReadTrigger: Equatable {
    let atBottom: Bool
    let visible: Bool
    let latestSeq: Int
    let load: ChatThread.Load
}

private struct OfficialTitle: View {
    var body: some View {
        HStack(spacing: 10) {
            RecentOfficialAvatar(size: 36)
            VStack(alignment: .leading, spacing: 1) {
                OfficialName()
                    .accessibilityAddTraits(.isHeader)
                Text("Announcements from the Hydra team")
                    .font(.caption)
                    .foregroundStyle(HydraColors.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .frame(minHeight: 48)
        // The same glass as a friend's title, so the history scrolling under it stays legible.
        .background { Color.clear.glassEffect(.regular, in: Capsule()) }
        .accessibilityElement(children: .combine)
    }
}

/// "Hydra" with the official account's check.
private struct OfficialName: View {
    var body: some View {
        HStack(spacing: 6) {
            Text("Hydra")
                .font(HydraFont.titleMedium.weight(.bold))
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
            HydraIconImage(.checkCircle, size: 14, relativeTo: .caption)
                .font(.caption.weight(.semibold))
                .foregroundStyle(HydraColors.muted)
                .accessibilityLabel("Official Hydra account")
        }
    }
}

private struct OfficialEmpty: View {
    var body: some View {
        VStack(spacing: 8) {
            RecentOfficialAvatar(size: 56)
                .padding(.bottom, 8)
            Text("No messages yet")
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
            Text("News and updates from Hydra will show up here.")
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
