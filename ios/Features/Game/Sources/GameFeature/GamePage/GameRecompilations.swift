import SwiftUI
import Observation
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Android's `GameRecompilationsViewModel`: the game's community PC ports, reloaded whenever the
/// feature flag or connectivity changes, or on retry. A failed load keeps what was shown.
@MainActor @Observable
final class GameRecompilationsViewModel {
    private(set) var recompilations: [RecompilationSummary] = []

    @ObservationIgnored private let gameId: String
    @ObservationIgnored private let repository: any RecompilationsRepository
    @ObservationIgnored private let networkMonitor: any NetworkMonitor
    @ObservationIgnored let tasks = ViewModelTasks()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var enabled: Bool?
    @ObservationIgnored private var online: Bool?
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    init(gameId: String, repository: any RecompilationsRepository, networkMonitor: any NetworkMonitor) {
        self.gameId = gameId
        self.repository = repository
        self.networkMonitor = networkMonitor
    }

    convenience init(gameId: String, dependencies: HydraDependencies) {
        self.init(gameId: gameId, repository: dependencies.recompilations, networkMonitor: dependencies.networkMonitor)
    }

    func start() {
        guard !started else { return }
        started = true
        let enabledStream = repository.enabled
        let onlineStream = networkMonitor.isOnline
        tasks.add(Task { [weak self] in
            for await value in enabledStream {
                guard let self else { return }
                self.enabled = value
                self.reload()
            }
        })
        tasks.add(Task { [weak self] in
            for await value in onlineStream {
                guard let self else { return }
                self.online = value
                self.reload()
            }
        })
    }

    func retry() {
        reload()
    }

    /// Kotlin's `combine(enabled, isOnline, reloads).collectLatest`.
    private func reload() {
        guard let enabled, online != nil else { return }
        loadTask?.cancel()
        guard enabled else {
            recompilations = []
            return
        }
        let repository = repository
        let gameId = gameId
        let task = Task { [weak self] in
            // A failed load keeps what's shown; the next change or retry tries again.
            guard let found = try? await repository.forGame(gameId: gameId), let self, !Task.isCancelled else { return }
            self.recompilations = found
        }
        loadTask = task
        tasks.add(task)
    }
}

/// "PC versions": one card per recompilation, opening its page.
struct GameRecompilationsSection: View {
    let recompilations: [RecompilationSummary]
    let onClick: @MainActor (RecompilationSummary) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(String(localized: "PC versions", bundle: #bundle))
            VStack(spacing: 8) {
                ForEach(recompilations, id: \.self) { recompilation in
                    HydraCard(padding: 12, action: { onClick(recompilation) }) {
                        HStack(spacing: 12) {
                            RemoteImage(recompilation.iconUrl, placeholderColor: HydraColors.surfaceHighest)
                                .frame(width: 44, height: 44)
                                .clipShape(.hydraRounded(HydraRadius.medium))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(recompilation.name)
                                    .font(HydraFont.bodyLarge.weight(.semibold))
                                    .foregroundStyle(HydraColors.muted)
                                    .lineLimit(1)
                                HStack(spacing: 6) {
                                    TestedMedal(level: recompilation.tested.level, size: 14)
                                    Text(verbatim: "\(testedLevelLabel(recompilation.tested.level)) · \(recompilation.author)")
                                        .font(HydraFont.bodySmall)
                                        .foregroundStyle(HydraColors.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(HydraColors.secondary)
                                .accessibilityHidden(true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, GameLayout.sectionGap)
    }
}
