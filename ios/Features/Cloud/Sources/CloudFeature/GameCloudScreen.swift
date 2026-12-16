import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// One game's cloud saves: the active snapshot, legacy backups and emulator saves.
/// Android's `GameCloudScreen`.
public struct GameCloudScreen: View {
    @State private var model: GameCloudViewModel

    public init(gameId: String, title: String, recompilationSlug: String?, dependencies: HydraDependencies) {
        _model = State(initialValue: GameCloudViewModel(
            gameId: gameId, title: title, recompilationSlug: recompilationSlug,
            repository: dependencies.cloud, settings: dependencies.settings
        ))
    }

    public var body: some View {
        GameCloudContent(model: model)
            .task { await model.start() }
    }
}

struct GameCloudContent: View {
    let model: GameCloudViewModel
    @Environment(\.toast) private var toast
    @State private var confirmDeleteSnapshot = false
    @State private var renamingBackup: CloudBackup?
    @State private var deletingBackup: CloudBackup?
    @State private var renamingSave: EmulatorSave?
    @State private var deletingSave: EmulatorSave?

    var body: some View {
        let state = model.state
        Group {
            if state.active {
                list(state)
            } else {
                CloudNotActive()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HydraColors.background)
        .navigationTitle(state.title)
        .navigationSubtitle("Hydra Cloud")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            for await event in model.events { toast(Toast(event.message, style: event.isFailure ? .failure : .info)) }
        }
        .confirmationDialog(
            "Delete the cloud copy?", isPresented: $confirmDeleteSnapshot, titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { model.deleteSnapshot() }
        } message: {
            Text("This removes this game's saves from Hydra Cloud. Saves on your PC aren't touched.")
        }
        .confirmationDialog(
            "Delete this backup?", isPresented: present($deletingBackup), titleVisibility: .visible, presenting: deletingBackup
        ) { backup in
            Button("Delete", role: .destructive) { model.delete(backup) }
        } message: { _ in
            Text("It will be removed from Hydra Cloud for good.")
        }
        .confirmationDialog(
            "Delete this cloud save?", isPresented: present($deletingSave), titleVisibility: .visible, presenting: deletingSave
        ) { save in
            Button("Delete", role: .destructive) { model.deleteEmulatorSave(save) }
        } message: { save in
            Text("\(save.name) will be permanently removed from Hydra Cloud. This cannot be undone.")
        }
        .modifier(RenameAlert(
            item: $renamingBackup, title: "Rename backup", message: "Give the backup a more descriptive name.",
            initial: { $0.label ?? "" }, onSave: model.rename
        ))
        .modifier(RenameAlert(
            item: $renamingSave, title: "Rename cloud save", message: "Give this save a label so it's easy to recognise.",
            initial: { $0.label ?? $0.fileName ?? "" }, onSave: model.renameEmulatorSave
        ))
        .sheet(isPresented: Binding(get: { state.files != nil }, set: { if !$0 { model.hideFiles() } })) {
            SnapshotFilesSheet(files: state.files ?? .loading) {
                if let id = state.snapshot.value??.id { model.showFiles(snapshotId: id) }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(HydraColors.background)
        }
    }

    private func present<T>(_ item: Binding<T?>) -> Binding<Bool> {
        Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
    }

    private func list(_ state: GameCloudUiState) -> some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                if let games = state.games.value {
                    CloudSummary(games: games, subscription: state.subscription)
                }
                HStack {
                    CloudSectionTitle(title: "Cloud saves")
                    Spacer(minLength: 8)
                    if let snapshot = state.snapshot.value { SnapshotStatusPill(synced: snapshot != nil) }
                }
                snapshotSection(state)
                backupsSection(state)
                emulatorSection(state)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollEdgeEffectStyle(.soft, for: .top)
        .refreshable { await model.pullToRefresh() }
    }

    @ViewBuilder
    private func snapshotSection(_ state: GameCloudUiState) -> some View {
        switch state.snapshot {
        case .loading: CloudSkeleton(height: 120)
        case .failed: CloudLoadFailed { model.refresh() }
        case let .ready(snapshot):
            SnapshotCard(
                snapshot: snapshot, gameTitle: state.title, busy: state.busy,
                onDelete: { confirmDeleteSnapshot = true },
                onViewFiles: { if let snapshot { model.showFiles(snapshotId: snapshot.id) } }
            )
        }
    }

    @ViewBuilder
    private func backupsSection(_ state: GameCloudUiState) -> some View {
        let backups = state.backups
        if state.showsBackups, !(backups.value?.isEmpty ?? false) {
            VStack(alignment: .leading, spacing: 0) {
                CloudSectionTitle(
                    title: "Legacy backups",
                    count: backups.value.map { "\($0.count) / \(CloudRepositoryConstants.backupsPerGame)" }
                )
                Text("Backups made before the new cloud save system. They'll only be kept for a few months.")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
            switch backups {
            case .loading: CloudSkeleton(height: 112)
            case .failed: CloudLoadFailed { model.refresh() }
            case let .ready(list):
                ForEach(list, id: \.id) { backup in
                    BackupCard(
                        backup: backup, enabled: !state.busy,
                        onPin: { model.setPinned(backup, pinned: !backup.isPinned) },
                        onRename: { renamingBackup = backup },
                        onDelete: { deletingBackup = backup }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func emulatorSection(_ state: GameCloudUiState) -> some View {
        let saves = state.emulatorSaves
        if !(saves.value?.isEmpty ?? false) {
            VStack(alignment: .leading, spacing: 0) {
                CloudSectionTitle(title: "Emulator saves", count: saves.value.map { "\($0.count)" })
                Text("Memory card saves backed up from the emulators Hydra runs on your PC.")
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
            switch saves {
            case .loading: CloudSkeleton(height: 96)
            case .failed: CloudLoadFailed { model.refresh() }
            case let .ready(list):
                ForEach(list, id: \.id) { save in
                    EmulatorSaveCard(
                        save: save, enabled: !state.busy,
                        onRename: { renamingSave = save },
                        onDelete: { deletingSave = save }
                    )
                }
            }
        }
    }
}

/// Rename in an alert with a text field. Save stays disabled until the name changed.
private struct RenameAlert<Item: Identifiable & Sendable>: ViewModifier {
    @Binding var item: Item?
    let title: String
    let message: String
    let initial: (Item) -> String
    let onSave: (Item, String) -> Void
    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .onChange(of: item?.id) {
                if let item { name = initial(item) }
            }
            .alert(title, isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } })) {
                TextField("Backup name", text: $name)
                    .textInputAutocapitalization(.sentences)
                    .onChange(of: name) { _, value in
                        if value.count > CloudRepositoryConstants.backupLabelMax {
                            name = String(value.prefix(CloudRepositoryConstants.backupLabelMax))
                        }
                    }
                Button("Cancel", role: .cancel) {}
                Button("Save changes") {
                    if let item { onSave(item, name) }
                }
                .disabled(!canSave)
            } message: {
                Text(message)
            }
    }

    private var canSave: Bool {
        guard let item else { return false }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != initial(item)
    }
}

extension CloudBackup: @retroactive Identifiable {}
extension EmulatorSave: @retroactive Identifiable {}

private struct SnapshotStatusPill: View {
    let synced: Bool

    var body: some View {
        Text(synced ? "Synchronized" : "Not created")
            .font(HydraFont.labelSmall)
            .foregroundStyle(synced ? HydraColors.successText : HydraColors.body)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(synced ? HydraColors.successText.opacity(0.12) : HydraColors.divider, in: .capsule)
            .overlay(Capsule().strokeBorder(synced ? HydraColors.successText.opacity(0.35) : HydraColors.borderStrong))
    }
}

private struct CardPcNote: View {
    var body: some View {
        HydraDivider()
        HStack(alignment: .top, spacing: 12) {
            HydraIconImage(.monitor, size: 18).foregroundStyle(HydraColors.secondary)
            Text("Syncing and restoring saves happen in Hydra on your PC.")
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.body)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct SnapshotCard: View {
    let snapshot: CloudSnapshot?
    let gameTitle: String
    let busy: Bool
    let onDelete: () -> Void
    let onViewFiles: () -> Void

    var body: some View {
        HydraCard {
            if let snapshot {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Active snapshot").font(HydraFont.bodyLarge).foregroundStyle(HydraColors.muted)
                    VStack(alignment: .leading, spacing: 6) {
                        CloudMetaLine(icon: .clock, text: CloudFormat.dateTime(snapshot.updatedAt))
                        CloudMetaLine(icon: .folder, text: CloudFormat.files(snapshot.fileCount) + " · " + CloudFormat.bytes(snapshot.sizeBytes))
                    }
                    .padding(.top, 8)
                    Button(action: onViewFiles) {
                        Label("View files", systemImage: "folder").frame(maxWidth: .infinity)
                    }
                    .hydraButton(.outline)
                    .padding(.top, 16)
                    Button(role: .destructive, action: onDelete) {
                        Label("Delete cloud copy", systemImage: "trash").frame(maxWidth: .infinity)
                    }
                    .hydraButton(.danger)
                    .disabled(busy)
                    .padding(.top, 8)
                }
                .padding(16)
            } else {
                HStack(alignment: .top, spacing: 14) {
                    HydraIconImage(.cloudOff, size: 20)
                        .foregroundStyle(HydraColors.body)
                        .frame(width: 44, height: 44)
                        .background(HydraColors.border, in: .hydraRounded(HydraRadius.medium))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No cloud copy of \(gameTitle) yet").font(HydraFont.bodyLarge).foregroundStyle(HydraColors.muted)
                        Text("No saves have been uploaded to the cloud for this game.")
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.init(top: 16, leading: 16, bottom: 14, trailing: 16))
            }
            CardPcNote()
        }
    }
}

private struct BackupCard: View {
    let backup: CloudBackup
    let enabled: Bool
    let onPin: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HydraCard(padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 4)) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        if backup.isPinned {
                            HydraIconImage(.pin, size: 14).foregroundStyle(HydraColors.body).accessibilityLabel("Pinned")
                        }
                        Text(backup.label ?? "Backup from \(CloudFormat.mediumDate(backup.createdAt))")
                            .font(HydraFont.bodyLarge)
                            .foregroundStyle(HydraColors.muted)
                            .lineLimit(2)
                        Text(CloudFormat.bytes(backup.sizeBytes)).font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary)
                    }
                    if let hostname = backup.hostname { CloudMetaLine(icon: .monitor, text: hostname) }
                    CloudMetaLine(icon: .clock, text: CloudFormat.dateTime(backup.createdAt))
                }
                .padding(.top, 4)
                Spacer(minLength: 0)
                Menu {
                    Button(backup.isPinned ? "Unpin" : "Pin so automatic backups don't overwrite it", systemImage: "pin", action: onPin)
                    Button("Rename", systemImage: "pencil", action: onRename)
                    if !backup.isPinned {
                        Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                    }
                } label: {
                    HydraIconImage(.moreVertical, size: 20)
                        .foregroundStyle(HydraColors.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .disabled(!enabled)
                .accessibilityLabel("Backup options")
            }
        }
    }
}

private struct EmulatorSaveCard: View {
    let save: EmulatorSave
    let enabled: Bool
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HydraCard(padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 4)) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(save.name).font(HydraFont.bodyLarge).foregroundStyle(HydraColors.muted).lineLimit(2)
                        if let size = save.sizeBytes {
                            Text(CloudFormat.bytes(size)).font(HydraFont.labelSmall).foregroundStyle(HydraColors.secondary)
                        }
                    }
                    if let fileName = save.fileName, fileName != save.name { CloudMetaLine(icon: .folder, text: fileName) }
                    if let hostname = save.hostname { CloudMetaLine(icon: .monitor, text: hostname) }
                    if let modifiedAt = save.modifiedAt { CloudMetaLine(icon: .clock, text: CloudFormat.dateTime(modifiedAt)) }
                }
                .padding(.top, 4)
                Spacer(minLength: 0)
                Menu {
                    Button("Rename cloud save", systemImage: "pencil", action: onRename)
                    Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    HydraIconImage(.moreVertical, size: 20)
                        .foregroundStyle(HydraColors.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .disabled(!enabled)
                .accessibilityLabel("Save options")
            }
        }
    }
}

struct SnapshotFilesSheet: View {
    let files: CloudLoad<[CloudSnapshotFile]>
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Files in the cloud")
                .font(HydraFont.titleLarge)
                .foregroundStyle(HydraColors.muted)
                .padding(.horizontal, 24)
                .padding(.top, 24)
            switch files {
            case .loading:
                ProgressView().tint(HydraColors.muted).frame(maxWidth: .infinity, minHeight: 160)
            case .failed:
                CloudLoadFailed(title: "Couldn't load the files", onRetry: onRetry)
            case let .ready(list):
                Text(CloudFormat.files(list.count) + " · " + CloudFormat.bytes(list.reduce(0) { $0 + $1.sizeBytes }))
                    .font(HydraFont.bodySmall)
                    .foregroundStyle(HydraColors.secondary)
                    .padding(.horizontal, 24)
                    .padding(.top, 4)
                    .padding(.bottom, 8)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Self.roots(list), id: \.key) { root in
                            Text(CloudFormat.variantLabel(root.variant) + " · " + root.rawPath)
                                .font(HydraFont.labelLarge)
                                .foregroundStyle(HydraColors.muted)
                                .padding(.horizontal, 24)
                                .padding(.top, 12)
                                .padding(.bottom, 4)
                            ForEach(root.files, id: \.relativePath) { file in
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(file.relativePath).font(HydraFont.body).foregroundStyle(HydraColors.body)
                                    Text(([CloudFormat.bytes(file.sizeBytes)] + (file.modifiedAt.map { [CloudFormat.dateTime($0)] } ?? [])).joined(separator: " · "))
                                        .font(HydraFont.labelSmall)
                                        .foregroundStyle(HydraColors.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 24)
                                .padding(.vertical, 6)
                            }
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    struct Root {
        let variant: SnapshotVariant
        let rawPath: String
        var files: [CloudSnapshotFile]
        var key: String { "\(variant)-\(rawPath)" }
    }

    /// Files grouped by where they live, in the order the roots first appear, each sorted by path
    /// ignoring case.
    static func roots(_ files: [CloudSnapshotFile]) -> [Root] {
        var roots: [Root] = []
        for file in files {
            if let index = roots.firstIndex(where: { $0.variant == file.variant && $0.rawPath == file.rawPath }) {
                roots[index].files.append(file)
            } else {
                roots.append(Root(variant: file.variant, rawPath: file.rawPath, files: [file]))
            }
        }
        return roots.map { root in
            var root = root
            root.files.sort { $0.relativePath.caseInsensitiveCompare($1.relativePath) == .orderedAscending }
            return root
        }
    }
}

#Preview("Game cloud") {
    NavigationStack {
        GameCloudScreen(gameId: FakeData.witcher.id, title: FakeData.witcher.title, recompilationSlug: nil, dependencies: .fake())
    }
    .preferredColorScheme(.dark)
}

#Preview("Emulator saves") {
    NavigationStack {
        GameCloudScreen(gameId: FakeData.classic.id, title: FakeData.classic.title, recompilationSlug: nil, dependencies: .fake())
    }
    .preferredColorScheme(.dark)
}
