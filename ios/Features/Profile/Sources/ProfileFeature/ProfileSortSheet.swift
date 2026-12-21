import SwiftUI
import HydraData
import HydraDesign
import HydraModel
import HydraUI

/// Sort & filter for the tab that shows: the library's order and platform, the souvenirs' order
/// and grouping, or the screenshots' order and game.
struct ProfileSortSheet: View {
    let tab: ProfileTab
    let galleryFilter: GalleryFilter
    let isCloudSubscriber: Bool
    let model: ProfileViewModel
    @Binding var groupByGame: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if tab == .library {
                let sorts = ProfileLibrarySort.allCases.filter { $0 != .achievements || isCloudSubscriber }
                options(String(localized: "Sort by", bundle: #bundle), sorts, selected: model.library.sort, label: \.label) { model.setLibrarySort($0) }
                options(String(localized: "Platform", bundle: #bundle), ProfileLibraryPlatform.allCases, selected: model.library.platform, label: \.label) { model.setLibraryPlatform($0) }
            } else if galleryFilter == .souvenirs {
                options(String(localized: "Sort by", bundle: #bundle), SouvenirSort.allCases, selected: model.souvenirs.sort, label: \.label) { model.setSouvenirSort($0) }
                options(String(localized: "Grouping", bundle: #bundle), [false, true], selected: groupByGame, label: { $0 ? String(localized: "Group by game", bundle: #bundle) : String(localized: "No grouping", bundle: #bundle) }) { groupByGame = $0 }
            } else {
                options(String(localized: "Sort by", bundle: #bundle), ScreenshotSort.allCases, selected: model.screenshots.sort, label: \.label) { model.setScreenshotSort($0) }
                if !model.screenshots.games.isEmpty {
                    options(String(localized: "Game", bundle: #bundle), [nil] + model.screenshots.games, selected: model.screenshots.game, label: screenshotGameLabel) { model.setScreenshotGame($0) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
        .fittedSheet {
            SheetTitle(String(localized: "Sort & filter", bundle: #bundle))
        }
    }

    private func options<Option: Equatable>(
        _ title: String,
        _ options: [Option],
        selected: Option,
        label: @escaping (Option) -> String,
        onSelect: @escaping @MainActor (Option) -> Void
    ) -> some View {
        SheetSection(title) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                SheetChip(label(option), selected: option == selected) { onSelect(option) }
            }
        }
    }
}

/// "All games", or a game's title (or "Custom games") with its count.
func screenshotGameLabel(_ game: ScreenshotGameFilter?) -> String {
    guard let game else { return String(localized: "All games", bundle: #bundle) }
    let title = (game.isCustom ? nil : game.title) ?? String(localized: "Custom games", bundle: #bundle)
    return String(localized: "\(title) (\(game.count))", bundle: #bundle)
}

extension SouvenirSort {
    var label: String {
        switch self {
        case .recent: String(localized: "Most recent", bundle: #bundle)
        case .oldest: String(localized: "Oldest first", bundle: #bundle)
        case .rarest: String(localized: "Rarest first", bundle: #bundle)
        }
    }
}

extension ScreenshotSort {
    var label: String {
        switch self {
        case .recent: String(localized: "Recent", bundle: #bundle)
        case .top: String(localized: "Top", bundle: #bundle)
        }
    }
}

#Preview("Library sort") {
    @Previewable @State var shown = true
    @Previewable @State var group = false
    let dependencies = HydraDependencies.fake()
    let model = ProfileViewModel(userId: FakeData.me.id, displayName: nil, avatarURL: nil, isCloudSubscriber: true, souvenirId: nil, dependencies: dependencies)
    Color.clear
        .sheet(isPresented: $shown) {
            ProfileSortSheet(tab: .library, galleryFilter: .all, isCloudSubscriber: true, model: model, groupByGame: $group)
        }
        .preferredColorScheme(.dark)
}
