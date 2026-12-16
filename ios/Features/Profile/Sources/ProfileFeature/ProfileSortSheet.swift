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
        VStack(alignment: .leading, spacing: 0) {
            SheetTitle("Sort & filter")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if tab == .library {
                        let sorts = ProfileLibrarySort.allCases.filter { $0 != .achievements || isCloudSubscriber }
                        options("Sort by", sorts, selected: model.library.sort, label: \.label) { model.setLibrarySort($0) }
                        options("Platform", ProfileLibraryPlatform.allCases, selected: model.library.platform, label: \.label) { model.setLibraryPlatform($0) }
                    } else if galleryFilter == .souvenirs {
                        options("Sort by", SouvenirSort.allCases, selected: model.souvenirs.sort, label: \.label) { model.setSouvenirSort($0) }
                        options("Grouping", [false, true], selected: groupByGame, label: { $0 ? "Group by game" : "No grouping" }) { groupByGame = $0 }
                    } else {
                        options("Sort by", ScreenshotSort.allCases, selected: model.screenshots.sort, label: \.label) { model.setScreenshotSort($0) }
                        if !model.screenshots.games.isEmpty {
                            options("Game", [nil] + model.screenshots.games, selected: model.screenshots.game, label: screenshotGameLabel) { model.setScreenshotGame($0) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.top, 8)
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
    guard let game else { return "All games" }
    let title = game.isCustom ? nil : game.title
    return "\(title ?? "Custom games") (\(game.count))"
}

extension SouvenirSort {
    var label: String {
        switch self {
        case .recent: "Most recent"
        case .oldest: "Oldest first"
        case .rarest: "Rarest first"
        }
    }
}

extension ScreenshotSort {
    var label: String {
        switch self {
        case .recent: "Recent"
        case .top: "Top"
        }
    }
}

#Preview("Library sort") {
    @Previewable @State var shown = true
    @Previewable @State var group = false
    let dependencies = HydraDependencies.fake()
    let model = ProfileViewModel(userId: FakeData.me.id, displayName: nil, avatarURL: nil, isCloudSubscriber: true, souvenirId: nil, dependencies: dependencies)
    Color.clear
        .hydraSheet(isPresented: $shown) {
            ProfileSortSheet(tab: .library, galleryFilter: .all, isCloudSubscriber: true, model: model, groupByGame: $group)
        }
        .preferredColorScheme(.dark)
}
