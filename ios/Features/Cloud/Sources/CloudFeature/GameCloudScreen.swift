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
        var gameId = gameId, title = title
        #if DEBUG
        // `-HydraOpen cloud.emulator*` needs a Hydra Classics game, which `-HydraRoute gameCloud` isn't.
        if UserDefaults.standard.string(forKey: "HydraOpen")?.hasPrefix("cloud.emulator") == true {
            (gameId, title) = (FakeData.classic.id, FakeData.classic.title)
        }
        #endif
        var cloud = dependencies.cloud
        #if DEBUG
        cloud = DebugCloudRepository.wrap(cloud)
        #endif
        _model = State(initialValue: GameCloudViewModel(
            gameId: gameId, title: title, recompilationSlug: recompilationSlug,
            repository: cloud, settings: dependencies.settings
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
    // By id, as Android: a dialog whose backup or save leaves the list closes with it.
    @State private var renamingBackupId: String?
    @State private var deletingBackupId: String?
    @State private var renamingSaveId: String?
    @State private var deletingSaveId: String?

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
            for await event in model.events() { toast(Toast(event.message, style: event.isFailure ? .failure : .info)) }
        }
        .alert("Delete the cloud copy?", isPresented: $confirmDeleteSnapshot) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { model.deleteSnapshot() }
        } message: {
            Text("This removes this game's saves from Hydra Cloud. Saves on your PC aren't touched.")
        }
        .alert("Delete this backup?", isPresented: presented($deletingBackupId, while: backup(deletingBackupId) != nil), presenting: backup(deletingBackupId)) { backup in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                deletingBackupId = nil
                model.delete(backup)
            }
        } message: { _ in
            Text("It will be removed from Hydra Cloud for good.")
        }
        .alert("Delete this cloud save?", isPresented: presented($deletingSaveId, while: save(deletingSaveId) != nil), presenting: save(deletingSaveId)) { save in
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                deletingSaveId = nil
                model.deleteEmulatorSave(save)
            }
        } message: { save in
            Text("\(save.name) will be permanently removed from Hydra Cloud. This cannot be undone.")
        }
        .modifier(RenameAlert(
            item: Binding(get: { backup(renamingBackupId) }, set: { renamingBackupId = $0?.id }),
            title: "Rename backup", message: "Give the backup a more descriptive name.",
            initial: { $0.label ?? "" }, onSave: model.rename
        ))
        .modifier(RenameAlert(
            item: Binding(get: { save(renamingSaveId) }, set: { renamingSaveId = $0?.id }),
            title: "Rename cloud save", message: "Give this save a label so it's easy to recognise.",
            initial: { $0.label ?? $0.fileName ?? "" }, onSave: model.renameEmulatorSave
        ))
        .hydraSheet(isPresented: Binding(get: { state.files != nil }, set: { if !$0 { model.hideFiles() } })) {
            SnapshotFilesSheet(files: state.files ?? .loading) {
                if let id = state.snapshot.value??.id { model.showFiles(snapshotId: id) }
            }
        }
        .onChange(of: state.backups) { forgetMissing() }
        .onChange(of: state.emulatorSaves) { forgetMissing() }
        #if DEBUG
        .onChange(of: state.backups.isReady && state.snapshot.isReady && state.emulatorSaves.isReady, initial: true) { _, ready in
            if ready { openDebugState(state) }
        }
        #endif
    }

    private func backup(_ id: String?) -> CloudBackup? {
        id.flatMap { id in model.state.backups.value?.first { $0.id == id } }
    }

    private func save(_ id: String?) -> EmulatorSave? {
        id.flatMap { id in model.state.emulatorSaves.value?.first { $0.id == id } }
    }

    /// A loaded list without the item closes its dialog for good; while a list reloads the dialog
    /// only hides, and comes back if the item does (Android's `find { it.id == … }`).
    private func forgetMissing() {
        if let backups = model.state.backups.value {
            if let id = renamingBackupId, !backups.contains(where: { $0.id == id }) { renamingBackupId = nil }
            if let id = deletingBackupId, !backups.contains(where: { $0.id == id }) { deletingBackupId = nil }
        }
        if let saves = model.state.emulatorSaves.value {
            if let id = renamingSaveId, !saves.contains(where: { $0.id == id }) { renamingSaveId = nil }
            if let id = deletingSaveId, !saves.contains(where: { $0.id == id }) { deletingSaveId = nil }
        }
    }

    private func presented(_ id: Binding<String?>, while shown: Bool) -> Binding<Bool> {
        Binding(get: { shown }, set: { if !$0 { id.wrappedValue = nil } })
    }

    #if DEBUG
    /// The `-HydraOpen cloud.*` states listed in `CloudSavesScreen.swift`.
    private func openDebugState(_ state: GameCloudUiState) {
        let backups = state.backups.value ?? []
        let saves = state.emulatorSaves.value ?? []
        if DebugOpen.take("cloud.deleteSnapshot") { confirmDeleteSnapshot = true }
        if DebugOpen.take("cloud.files") || DebugOpen.take("cloud.filesLoading") || DebugOpen.take("cloud.filesFailed"),
           let id = state.snapshot.value??.id {
            model.showFiles(snapshotId: id)
        }
        if DebugOpen.take("cloud.renameBackup") { renamingBackupId = backups.first { $0.label != nil }?.id }
        if DebugOpen.take("cloud.deleteBackup") { deletingBackupId = backups.first { !$0.isPinned }?.id }
        if DebugOpen.take("cloud.emulatorRename") { renamingSaveId = saves.first?.id }
        if DebugOpen.take("cloud.emulatorDelete") { deletingSaveId = saves.first?.id }
    }
    #endif

    @ViewBuilder
    private func snapshotPill(_ state: GameCloudUiState) -> some View {
        if let snapshot = state.snapshot.value { SnapshotStatusPill(synced: snapshot != nil) }
    }

    private func list(_ state: GameCloudUiState) -> some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                if let games = state.games.value {
                    CloudSummary(games: games, subscription: state.subscription)
                }
                // The status pill goes under the title at the accessibility sizes, so neither truncates.
                ViewThatFits(in: .horizontal) {
                    HStack {
                        CloudSectionTitle(title: "Cloud saves")
                        Spacer(minLength: 8)
                        snapshotPill(state)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        CloudSectionTitle(title: "Cloud saves")
                        snapshotPill(state)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                        onRename: { renamingBackupId = backup.id },
                        onDelete: { deletingBackupId = backup.id }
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
                        onRename: { renamingSaveId = save.id },
                        onDelete: { deletingSaveId = save.id }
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
            HydraIconImage(.monitor, size: 18).foregroundStyle(HydraColors.secondary).accessibilityHidden(true)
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
                    Text("Active snapshot").font(HydraFont.bodyLarge).fontWeight(.semibold).foregroundStyle(HydraColors.muted)
                    VStack(alignment: .leading, spacing: 6) {
                        CloudMetaLine(icon: .clock, text: CloudFormat.dateTime(snapshot.updatedAt))
                        CloudMetaLine(icon: .folder, text: CloudFormat.files(snapshot.fileCount) + " · " + CloudFormat.bytes(snapshot.sizeBytes))
                    }
                    .padding(.top, 8)
                    Button(action: onViewFiles) {
                        Label("View files", hydraIcon: .folder).frame(maxWidth: .infinity)
                    }
                    .hydraButton(.outline)
                    .padding(.top, 16)
                    Button(role: .destructive, action: onDelete) {
                        Label("Delete cloud copy", hydraIcon: .trash).frame(maxWidth: .infinity)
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
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("No cloud copy of \(gameTitle) yet").font(HydraFont.bodyLarge).fontWeight(.semibold).foregroundStyle(HydraColors.muted)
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
                            .fontWeight(.semibold)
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
                        Text(save.name).font(HydraFont.bodyLarge).fontWeight(.semibold).foregroundStyle(HydraColors.muted).lineLimit(2)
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

