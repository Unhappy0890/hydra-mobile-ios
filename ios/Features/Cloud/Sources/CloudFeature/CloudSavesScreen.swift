import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

// `-HydraOpen` states (Debug, with `-HydraFakes YES`):
// - `cloud.giftPrompt`: the gift prompt over any screen (the fake notifications hold no gift).
// - `cloud.giftPromptFailed`: the prompt after an accept that failed.
// With `-HydraRoute gameCloud`:
// - `cloud.deleteSnapshot`: "Delete the cloud copy?".
// - `cloud.files`: the "Files in the cloud" sheet.
// - `cloud.renameBackup`, `cloud.deleteBackup`: the rename alert and delete confirmation of a backup.
// With `-HydraRoute gameCloudClassics` (the fake Hydra Classics game, which has an emulator save):
// - `cloud.emulatorRename`, `cloud.emulatorDelete`: the rename alert and delete confirmation of a save.
// The backup and save option menus are system menus and can't be opened without a tap.
// Load states, on any cloud screen (`cloudSaves`, `gameCloud`, `cloudGift`):
// - `cloud.loading`, `cloud.failed`, `cloud.empty`: every load hangs, fails, or finds nothing.
// - `cloud.inactive`: Hydra Cloud isn't active.
// - `cloud.giftHandled`: the gift was already accepted.
// - `cloud.filesLoading`, `cloud.filesFailed` (with `gameCloud`): the files sheet, loading or failed.

/// Every game with saves in Hydra Cloud. Android's `CloudSavesScreen`.
public struct CloudSavesScreen: View {
    @State private var model: CloudSavesViewModel

    public init(dependencies: HydraDependencies) {
        var cloud = dependencies.cloud
        #if DEBUG
        cloud = DebugCloudRepository.wrap(cloud)
        #endif
        _model = State(initialValue: CloudSavesViewModel(repository: cloud, settings: dependencies.settings))
    }

    public var body: some View {
        CloudSavesContent(model: model)
            .task { await model.start() }
    }
}

private struct CloudSavesContent: View {
    let model: CloudSavesViewModel
    @Environment(\.navigate) private var navigate
    @Environment(\.toast) private var toast

    var body: some View {
        let state = model.state
        Group {
            if !state.active {
                CloudNotActive()
            } else {
                switch state.games {
                case .loading:
                    VStack(spacing: 8) {
                        ForEach(0..<4, id: \.self) { _ in CloudSkeleton(height: 92) }
                    }
                    .padding(16)
                    .frame(maxHeight: .infinity, alignment: .top)
                case .failed:
                    CloudLoadFailed { model.refresh() }
                case let .ready(games):
                    list(games, subscription: state.subscription)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .navigationTitle("Cloud saves")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            for await _ in model.refreshFailures() { toast(Toast("Couldn't load your cloud saves", style: .failure)) }
        }
    }

    private func list(_ games: [CloudGame], subscription: CloudSubscription?) -> some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                CloudSummary(games: games, subscription: subscription)
                CloudPcNote()
                CloudSectionTitle(title: "Your games", count: "\(games.count)")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                if games.isEmpty {
                    EmptyState(icon: .cloud, title: "No cloud saves yet", message: "Saves you sync from Hydra on your PC show up here.")
                }
                ForEach(games, id: \.listId) { game in
                    CloudGameCard(game: game) {
                        navigate(.gameCloud(gameId: game.gameId, title: game.title, recompilationSlug: game.recompilationSlug))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .refreshable { await model.pullToRefresh() }
    }
}

private struct CloudGameCard: View {
    let game: CloudGame
    let onClick: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // One line each, as Android; at the accessibility sizes the lines wrap and the tag goes
        // under the title, or a long title would be a few letters and an ellipsis.
        let large = typeSize.isAccessibilitySize
        HydraCard(padding: 16, action: onClick) {
            HStack(spacing: 14) {
                CloudGameIcon(url: game.iconUrl)
                VStack(alignment: .leading, spacing: 6) {
                    let titleRow = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
                    titleRow {
                        Text(game.title)
                            .font(HydraFont.bodyLarge)
                            .fontWeight(.semibold)
                            .foregroundStyle(HydraColors.muted)
                            .lineLimit(large ? 3 : 1)
                        if game.backups != nil { BackupsTag() }
                    }
                    Text(detail.joined(separator: " • "))
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.body)
                        .lineLimit(large ? 4 : 1)
                    if let hostname = game.snapshot?.hostname { CloudMetaLine(icon: .monitor, text: hostname) }
                }
                Spacer(minLength: 0)
                HydraIconImage(.chevronRight, size: 18).foregroundStyle(HydraColors.secondary).accessibilityHidden(true)
            }
        }
    }

    private var detail: [String] {
        if let snapshot = game.snapshot {
            [CloudFormat.files(snapshot.fileCount), CloudFormat.bytes(snapshot.sizeBytes), CloudFormat.dateTime(snapshot.updatedAt)]
        } else if let backups = game.backups {
            ["\(backups.count) of \(CloudRepositoryConstants.backupsPerGame) backups", CloudFormat.bytes(backups.sizeBytes)]
        } else {
            []
        }
    }
}

private struct CloudGameIcon: View {
    let url: String?

    var body: some View {
        ZStack {
            HydraColors.surfaceHighest
            HydraIconImage(.gamepad, size: 22).foregroundStyle(HydraColors.secondary)
            if let url { RemoteImage(url, placeholderColor: .clear) }
        }
        .frame(width: 48, height: 48)
        .clipShape(.hydraRounded(HydraRadius.small))
        .accessibilityHidden(true)
    }
}

private struct BackupsTag: View {
    var body: some View {
        Text("Backups")
            .font(HydraFont.labelSmall)
            .foregroundStyle(HydraColors.muted)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(
                LinearGradient(colors: [HydraColors.brandBlue, HydraColors.brandTeal], startPoint: .leading, endPoint: .trailing),
                in: .hydraRounded(HydraRadius.extraSmall)
            )
    }
}

#Preview("Cloud saves") {
    NavigationStack { CloudSavesScreen(dependencies: .fake()) }
        .preferredColorScheme(.dark)
}

#Preview("Not active") {
    NavigationStack {
        CloudSavesContent(model: CloudSavesViewModel(repository: FakeCloudRepository(active: false), settings: FakeSettingsRepository()))
    }
    .preferredColorScheme(.dark)
}

extension CloudGame {
    /// A game can have one entry per recompilation.
    var listId: String { gameId + (recompilationSlug ?? "") }
}
