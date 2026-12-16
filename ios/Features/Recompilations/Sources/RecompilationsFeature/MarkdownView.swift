import SwiftUI
import UIKit
import HydraDesign

/// Android's `HydraMarkdown`: the document in Hydra's type and colours. Links stay inert, as on
/// Android (its `InertUriHandler`). `blocks` limits it to the preview.
struct MarkdownView: View {
    let blocks: [MarkdownBlock]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks) { block in
                BlockView(block: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BlockView: View {
    let block: MarkdownBlock

    var body: some View {
        content
            .padding(.leading, CGFloat(max(block.listDepth - 1, 0)) * 16)
            .modifier(QuoteStyle(inQuote: block.inQuote))
    }

    @ViewBuilder
    private var content: some View {
        switch block.kind {
        case .paragraph:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let marker = block.listMarker {
                    Text(marker).font(HydraFont.body).foregroundStyle(HydraColors.body)
                } else if block.listDepth > 0 {
                    Color.clear.frame(width: 14, height: 1)
                }
                Text(block.text)
                    .font(HydraFont.body)
                    .foregroundStyle(block.inQuote ? HydraColors.secondary : HydraColors.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case let .heading(level):
            Text(block.text)
                .font(Self.headingFont(level))
                .foregroundStyle(HydraColors.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
        case .code:
            ScrollView(.horizontal, showsIndicators: false) {
                Text(block.text)
                    .font(HydraFont.bodySmall.monospaced())
                    .foregroundStyle(HydraColors.muted)
                    .fixedSize()
                    .padding(12)
            }
            .background(HydraColors.surfaceLow, in: .hydraRounded(HydraRadius.medium))
        case let .image(url, alt):
            MarkdownImage(url: url, alt: alt)
        case .rule:
            HydraDivider(color: HydraColors.border).padding(.vertical, 8)
        case let .table(rows):
            MarkdownTable(rows: rows)
        }
    }

    private static func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: HydraFont.titleLarge
        case 2: HydraFont.titleMedium.weight(.semibold)
        case 3: HydraFont.titleSmall
        case 4: HydraFont.bodyLarge.weight(.semibold)
        case 5: HydraFont.body.weight(.semibold)
        default: HydraFont.bodySmall.weight(.semibold)
        }
    }
}

private struct QuoteStyle: ViewModifier {
    let inQuote: Bool

    func body(content: Content) -> some View {
        if inQuote {
            content
                .padding(.leading, 12)
                .overlay(alignment: .leading) { HydraColors.border.frame(width: 3) }
        } else {
            content
        }
    }
}

private struct MarkdownTable: View {
    let rows: [[AttributedString]]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                ForEach(rows.indices, id: \.self) { row in
                    GridRow {
                        ForEach(rows[row].indices, id: \.self) { column in
                            Text(rows[row][column])
                                .font(row == 0 ? HydraFont.body.weight(.semibold) : HydraFont.body)
                                .foregroundStyle(row == 0 ? HydraColors.muted : HydraColors.body)
                        }
                    }
                    if row == 0 { Divider().gridCellUnsizedAxes(.horizontal) }
                }
            }
            .padding(12)
        }
        .background(HydraColors.surfaceLow, in: .hydraRounded(HydraRadius.medium))
    }
}

/// A README picture at the width of the column and its own shape. What loaded keeps its size
/// (Android's `loadedSizes`), so scrolling back doesn't jump; one that fails takes no room.
private struct MarkdownImage: View {
    let url: String
    let alt: String
    @State private var phase: Phase = .loading

    private enum Phase { case loading, loaded(UIImage), failed }
    @State private var animation: RemoteAnimatedImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch phase {
            case .loading:
                HydraColors.surfaceLow.frame(height: 120).clipShape(.hydraRounded(HydraRadius.medium))
            case let .loaded(image):
                Group {
                    if let animation {
                        // Android's Coil plays README GIFs and animated WebPs (`coil-gif`).
                        AnimatedImage(animation)
                    } else {
                        Image(uiImage: image).resizable()
                    }
                }
                .aspectRatio(image.size, contentMode: .fit)
                .frame(maxWidth: image.size.width)
                .accessibilityElement()
                .accessibilityAddTraits(.isImage)
                .accessibilityLabel(alt)
                .accessibilityHidden(alt.isEmpty)
            case .failed:
                EmptyView()
            }
        }
        .task(id: url) {
            guard let request = RemoteImageRequest(url) else { phase = .failed; return }
            if let cached = RemoteImageLoader.shared.cachedImage(for: request) {
                phase = .loaded(cached)
                await loadAnimation(request, still: cached)
                return
            }
            if let image = await RemoteImageLoader.shared.firstImage(from: [request]) {
                phase = .loaded(image)
                await loadAnimation(request, still: image)
            } else if !Task.isCancelled {
                phase = .failed
            }
        }
    }

    /// The frames, when the picture is animated and motion is allowed. Decoded at the still's
    /// pixel size (the README never draws it larger), capped so a huge GIF stays affordable.
    private func loadAnimation(_ request: RemoteImageRequest, still image: UIImage) async {
        animation = nil
        guard !reduceMotion else { return }
        let pixels = max(image.size.width, image.size.height) * image.scale
        let longSide = min(Int(pixels.rounded(.up)), 1200)
        animation = try? await RemoteImageLoader.shared.animation(for: request, longSide: longSide)
    }
}
