import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

/// Your own screenshots of the game, or the community's best, with a way into all of them.
struct GameScreenshotsSection: View {
    let preview: GameScreenshotPreview
    let onScreenshotClick: @MainActor (_ screenshot: ScreenshotRef, _ browse: [ScreenshotRef]) -> Void
    let onSeeAll: @MainActor () -> Void
    @Environment(\.displayPreferences) private var display

    var body: some View {
        let communityHidden = !preview.mine && display.hideCommunityScreenshots
        let screenshots = communityHidden ? [] : preview.screenshots
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(preview.mine || communityHidden ? String(localized: "My Screenshots", bundle: #bundle) : String(localized: "Community Screenshots", bundle: #bundle))
            VStack(alignment: .leading, spacing: 8) {
                if screenshots.isEmpty {
                    Text("No screenshots for this game yet.", bundle: #bundle)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(HydraColors.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(screenshots, id: \.ref) { screenshot in
                            ScreenshotThumbnail(screenshot: screenshot, showComments: preview.showComments) {
                                onScreenshotClick(screenshot.ref, screenshots.map(\.ref))
                            }
                        }
                    }
                }
                if !preview.screenshots.isEmpty {
                    Button(action: onSeeAll) { Text("View all", bundle: #bundle).frame(maxWidth: .infinity) }
                        .hydraButton(.outline, size: .regular)
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.top, GameLayout.sectionGap)
    }
}

private struct ScreenshotThumbnail: View {
    let screenshot: Screenshot
    let showComments: Bool
    let onClick: @MainActor () -> Void
    @State private var spoilerShown = false

    var body: some View {
        let reveal = ScreenshotReveal(screenshot, spoilerShown: $spoilerShown)
        ScreenshotMedia(screenshot: screenshot, reveal: reveal, onClick: onClick)
            .overlay(alignment: .topTrailing) {
                if !reveal.hidden {
                    ScreenshotStats(screenshot: screenshot, showComments: showComments, onLike: nil)
                        .padding(6)
                }
            }
    }
}
