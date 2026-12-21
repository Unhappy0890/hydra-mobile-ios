import SwiftUI
import ImageIO
import PhotosUI
import CoreTransferable
import UniformTypeIdentifiers
import HydraDesign
import HydraModel

// Port of Android's `chat/ChatImages.kt`: how a message's images sit, their pending, checking,
// blocked and failed states, the composer's picked images, and (iOS) reading the photo picker's picks.

/// The API takes up to four images per message.
let imagesPerMessage = 4

struct ImageCell: Hashable, Sendable {
    let height: CGFloat
    let wide: Bool
}

struct ImageLayout: Hashable, Sendable {
    let width: CGFloat
    let columns: Int
    let cells: [ImageCell]
}

/// How a message's images sit, as on desktop: one keeps its shape, two to four fill a fixed-width
/// grid, with the first of three spanning the top.
func chatImageLayout(_ images: [ChatImage]) -> ImageLayout {
    switch images.count {
    case 0, 1:
        let image = images.first
        let fitted: (width: Float, height: Float)
        if let width = image?.width, let height = image?.height, width > 0, height > 0 {
            // Float math and round-half-up, as Kotlin's `Float.roundToInt()`.
            let scale = min(min(singleMax / Float(width), singleMax / Float(height)), 1)
            fitted = (Float(width) * scale, Float(height) * scale)
        } else {
            fitted = (singleMax, singleMax / defaultAspectRatio)
        }
        return ImageLayout(
            width: CGFloat(max(Int(fitted.width.rounded()), singleMinWidth)),
            columns: 1,
            cells: [ImageCell(height: CGFloat(max(Int(fitted.height.rounded()), singleMinHeight)), wide: false)]
        )
    case 2:
        return ImageLayout(width: groupWidth, columns: 2, cells: Array(repeating: ImageCell(height: 160, wide: false), count: 2))
    case 3:
        return ImageLayout(
            width: groupWidth,
            columns: 2,
            cells: [ImageCell(height: 156, wide: true), ImageCell(height: 104, wide: false), ImageCell(height: 104, wide: false)]
        )
    default:
        return ImageLayout(width: groupWidth, columns: 2, cells: Array(repeating: ImageCell(height: 120, wide: false), count: images.count))
    }
}

private let singleMax: Float = 280
private let singleMinWidth = 96
private let singleMinHeight = 64
private let defaultAspectRatio: Float = 16 / 9
private let groupWidth: CGFloat = 280
private let cellGap: CGFloat = 2
private let removedMinHeight: CGFloat = 112

/// The image rows of `layout`: which images share each row.
private func imageRows(_ layout: ImageLayout, count: Int) -> [[Int]] {
    var rows: [[Int]] = []
    var index = 0
    while index < count {
        let perRow = layout.columns == 1 || layout.cells[index].wide ? 1 : 2
        rows.append(Array(index..<min(index + perRow, count)))
        index += perRow
    }
    return rows
}

/// What `RemoteImage` can load: the API's URL, or a file URL for a prepared image (the fakes pass
/// a bare path).
func chatImageSource(_ url: String?) -> String? {
    guard let url, !url.isEmpty else { return nil }
    return url.hasPrefix("/") ? URL(fileURLWithPath: url).absoluteString : url
}

/// A message's images. Tapping opens one, or uncovers it first when it's a spoiler.
struct MessageImages: View {
    let message: ChatMessage
    let friendName: String
    let highlight: Highlight
    let revealed: Set<String>
    let actions: MessageActions?
    let onReveal: @MainActor (String) -> Void
    let onOpen: @MainActor (ChatImage) -> Void
    let onRetry: @MainActor () -> Void

    private let shape = RoundedRectangle(cornerRadius: BubbleShape.large, style: .continuous)

    var body: some View {
        let images = message.images
        let layout = chatImageLayout(images)
        if message.hidden {
            VStack(spacing: 4) {
                HydraIconImage(.eyeOff).font(.footnote).foregroundStyle(HydraColors.secondary)
                Text(String(localized: "chat_image_removed", defaultValue: "\(images.count) images removed", bundle: #bundle))
                    .font(HydraFont.bodySmall.weight(.semibold))
                    .foregroundStyle(HydraColors.body)
                Text("It broke the chat rules.", bundle: #bundle)
                    .font(.caption)
                    .foregroundStyle(HydraColors.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(16)
            .frame(width: layout.width)
            .frame(minHeight: max(layout.cells.first?.height ?? 0, removedMinHeight))
            .background(HydraColors.surfaceLow, in: shape)
            .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
            .ring(highlight, radius: BubbleShape.large)
            .accessibilityElement(children: .combine)
        } else {
            grid(images, layout)
        }
    }

    private func grid(_ images: [ChatImage], _ layout: ImageLayout) -> some View {
        ImageCells(images: images, layout: layout, status: message.status, revealed: revealed, onReveal: onReveal, onOpen: onOpen)
            .overlay(alignment: .bottom) { ImagesProgress(status: message.status, progress: message.uploadProgress) }
            .overlay { ImagesVeil(status: message.status, onRetry: onRetry) }
            .clipShape(shape)
            .contentShape(.contextMenuPreview, shape)
            .ring(highlight, radius: BubbleShape.large)
            .modifier(MessageActionsMenu(message: message, actions: actions))
    }
}

private struct ImageCells: View {
    let images: [ChatImage]
    let layout: ImageLayout
    let status: ChatMessage.Status
    let revealed: Set<String>
    let onReveal: @MainActor (String) -> Void
    let onOpen: @MainActor (ChatImage) -> Void

    var body: some View {
        let busy = status == .pending || status == .checking
        let blocked = status == .blocked
        let delivered = status == .sent
        VStack(spacing: cellGap) {
            ForEach(imageRows(layout, count: images.count), id: \.self) { row in
                HStack(spacing: cellGap) {
                    ForEach(row, id: \.self) { position in
                        let image = images[position]
                        let covered = image.spoiler && !blocked && !revealed.contains(image.id)
                        let action: (@MainActor () -> Void)? = if !delivered || image.url == nil {
                            nil
                        } else if covered {
                            { onReveal(image.id) }
                        } else {
                            { onOpen(image) }
                        }
                        ImageCellView(
                            image: image,
                            covered: covered,
                            blurred: blocked,
                            dimmed: busy || status == .failed,
                            label: Self.label(position: position, count: images.count, covered: covered),
                            onClick: action
                        )
                    }
                }
                .frame(height: layout.cells[row[0]].height)
            }
        }
        .frame(width: layout.width)
    }

    private static func label(position: Int, count: Int, covered: Bool) -> String {
        switch (count == 1, covered) {
        case (true, true): String(localized: "Show spoiler image", bundle: #bundle)
        case (true, false): String(localized: "Open image", bundle: #bundle)
        case (false, true): String(localized: "Show spoiler image \(position + 1) of \(count)", bundle: #bundle)
        case (false, false): String(localized: "Open image \(position + 1) of \(count)", bundle: #bundle)
        }
    }
}

/// The upload's progress, or a sweeping bar while the images are checked.
private struct ImagesProgress: View {
    let status: ChatMessage.Status
    let progress: Double

    var body: some View {
        if status == .checking {
            IndeterminateBar().frame(height: 3)
        } else if status == .pending {
            ProgressView(value: min(max(progress, 0), 1))
                .progressViewStyle(HydraProgressStyle(height: 3, color: HydraColors.muted, trackColor: HydraColors.muted.opacity(0.2)))
        }
    }
}

/// Over images that won't go: "Not sent" on blocked ones, Retry on failed ones.
private struct ImagesVeil: View {
    let status: ChatMessage.Status
    let onRetry: @MainActor () -> Void

    var body: some View {
        if status == .blocked {
            VStack(spacing: 6) {
                HydraIconImage(.eyeOff).font(.body)
                Text(String(localized: "chat_image_not_sent", defaultValue: "Not sent", bundle: #bundle)).font(HydraFont.bodySmall.weight(.semibold))
            }
            .foregroundStyle(HydraColors.muted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background.opacity(0.6))
        } else if status == .failed {
            Button(action: onRetry) {
                Label(String(localized: "Retry", bundle: #bundle), hydraIcon: .sync)
                    .font(HydraFont.bodySmall.weight(.semibold))
                    .foregroundStyle(HydraColors.muted)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(HydraColors.background.opacity(0.8), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

private struct ImageCellView: View {
    let image: ChatImage
    let covered: Bool
    let blurred: Bool
    let dimmed: Bool
    let label: String
    let onClick: (@MainActor () -> Void)?

    var body: some View {
        let hide = covered || blurred
        ZStack {
            HydraColors.surfaceHigh
            if let source = chatImageSource(image.url) {
                RemoteImage(source, placeholderColor: HydraColors.surfaceHigh)
                    .blur(radius: hide ? 28 : 0, opaque: true)
                    .opacity(dimmed ? 0.6 : 1)
            }
            if covered {
                Text("Spoiler", bundle: #bundle)
                    .textCase(.uppercase)
                    .font(.caption.weight(.bold))
                    .tracking(0.5)
                    .foregroundStyle(HydraColors.muted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(HydraColors.background.opacity(0.7), in: Capsule())
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .contentShape(.rect)
        .onTapGesture { onClick?() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(onClick != nil ? [.isButton, .isImage] : .isImage)
        .accessibilityAction { onClick?() }
    }
}

/// The "Checking" bar: a segment that sweeps across, still under Reduce Motion.
private struct IndeterminateBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                HydraColors.muted.opacity(0.2)
                if reduceMotion {
                    HydraColors.muted.frame(width: width * 0.4)
                } else {
                    TimelineView(.animation) { timeline in
                        let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
                        HydraColors.muted
                            .frame(width: width * 0.4)
                            .offset(x: (width * 1.4) * phase - width * 0.4)
                    }
                }
            }
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

/// The line under your own images until they're delivered.
struct ImagesStatusLine: View {
    let message: ChatMessage
    let onRetry: @MainActor () -> Void
    let onRemove: @MainActor () -> Void

    var body: some View {
        let count = message.images.count
        let content: (text: String, actions: [(String, @MainActor () -> Void)])? = switch message.status {
        case .pending: (String(localized: "Sending \(Int((message.uploadProgress * 100).rounded()))%", bundle: #bundle), [])
        case .checking: (String(localized: "chat_checking_images", defaultValue: "Checking \(count) images", bundle: #bundle), [])
        case .blocked: (String(localized: "chat_images_blocked", defaultValue: "Not sent. \(count) images may break the chat rules.", bundle: #bundle), [(String(localized: "Remove", bundle: #bundle), onRemove)])
        case .failed: (
            message.failure == .dailyImageLimit
                ? String(localized: "You've reached today's image limit. Try again tomorrow.", bundle: #bundle)
                : String(localized: "Couldn't send.", bundle: #bundle),
            [(String(localized: "Retry", bundle: #bundle), onRetry), (String(localized: "Remove", bundle: #bundle), onRemove)]
        )
        case .sent: nil
        }
        if let content {
            let error = message.status == .blocked || message.status == .failed
            HStack(spacing: 4) {
                if error { HydraIconImage(.alertCircle).font(.footnote).foregroundStyle(HydraColors.errorText) }
                Text(content.text)
                    .font(.caption)
                    .foregroundStyle(error ? HydraColors.errorText : ChatColors.metaText)
                    .padding(.vertical, content.actions.isEmpty ? 4 : 0)
                ForEach(content.actions, id: \.0) { label, action in
                    Button(action: action) {
                        Text(label).font(.caption.weight(.bold)).underline()
                    }
                    .buttonStyle(HydraTextButtonStyle())
                    .foregroundStyle(error ? HydraColors.errorText : HydraColors.muted)
                }
            }
            .padding(.top, 2)
            .padding(.horizontal, 4)
        }
    }
}

/// The images waiting in the composer, each with its spoiler and remove buttons.
struct ComposerImages: View {
    let images: [ChatDraftImage]
    let onToggleSpoiler: @MainActor (String) -> Void
    let onRemove: @MainActor (String) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(images.enumerated()), id: \.element.id) { index, image in
                    let name = String(localized: "Image \(index + 1)", bundle: #bundle)
                    let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                    LocalThumbnail(path: image.path)
                        .blur(radius: image.spoiler ? 12 : 0, opaque: true)
                        .frame(width: 88, height: 88)
                        .clipShape(shape)
                        .overlay(shape.strokeBorder(HydraColors.border, lineWidth: 1))
                        .overlay(alignment: .bottom) {
                            if image.spoiler {
                                // Below the buttons, which fill the top corner.
                                Text("Spoiler", bundle: #bundle)
                                    .textCase(.uppercase)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(HydraColors.muted)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(HydraColors.background.opacity(0.7), in: Capsule())
                                    .padding(.bottom, 8)
                                    .accessibilityHidden(true)
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            HStack(spacing: 0) {
                                ImageTool(icon: .eyeOff, label: String(localized: "Mark \(name) as spoiler", bundle: #bundle), selected: image.spoiler) { onToggleSpoiler(image.id) }
                                ImageTool(icon: .close, label: String(localized: "Remove \(name)", bundle: #bundle), selected: nil) { onRemove(image.id) }
                            }
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(name)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
        }
        .scrollIndicators(.hidden)
        .accessibilityLabel(String(localized: "Images to send", bundle: #bundle))
    }
}

/// A small round button over a composer image; its touch area reaches 40 pt. `selected` is nil for a plain button.
private struct ImageTool: View {
    let icon: HydraIcon
    let label: String
    let selected: Bool?
    let action: @MainActor () -> Void

    var body: some View {
        let on = selected == true
        Button(action: action) {
            HydraIconImage(icon)
                .font(.caption2.weight(.bold))
                .foregroundStyle(on ? HydraColors.background : HydraColors.muted)
                .frame(width: 24, height: 24)
                .background(on ? HydraColors.muted : HydraColors.background.opacity(0.8), in: Circle())
                .padding(2)
                .frame(width: 40, height: 40, alignment: .topTrailing)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected == true ? .isSelected : [])
        .accessibilityValue(selected.map { $0 ? String(localized: "On", bundle: #bundle) : String(localized: "Off", bundle: #bundle) } ?? "")
    }
}

/// A prepared image's thumbnail, decoded small and off the main thread.
private struct LocalThumbnail: View {
    let path: String
    @State private var thumbnail: UIImage?

    var body: some View {
        ZStack {
            HydraColors.surfaceHigh
            if let thumbnail {
                Image(uiImage: thumbnail).resizable().scaledToFill()
            }
        }
        .task(id: path) { thumbnail = await Self.load(path) }
    }

    @concurrent
    private static func load(_ path: String) async -> UIImage? {
        // A prepared copy is a bare path; a picked one may still be a `file://` URL.
        guard let url = chatImageSource(path).flatMap(URL.init(string:)),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 264,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}

func imageErrorText(_ error: ChatImageError) -> String {
    switch error {
    case .tooMany: String(localized: "Up to \(imagesPerMessage) images per message.", bundle: #bundle)
    case .unsupported: String(localized: "Only images can be sent.", bundle: #bundle)
    case .gifTooLarge: String(localized: "GIFs can be up to 8 MB.", bundle: #bundle)
    case .tooLarge: String(localized: "Too large to send. Images in one message can add up to 16 MB.", bundle: #bundle)
    case .unreadable: String(localized: "Couldn't read that image. Try another one.", bundle: #bundle)
    }
}

// MARK: - Photo picker

/// A picked photo copied out of the picker as a file, in its own format (GIFs stay animated):
/// what `ChatRepository.prepareImages` reads. The copy is the caller's to delete.
struct PickedImageFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            let ext = received.file.pathExtension
            let name = "chat-pick-\(UUID().uuidString)"
            let copy = FileManager.default.temporaryDirectory.appending(path: ext.isEmpty ? name : "\(name).\(ext)")
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedImageFile(url: copy)
        }
    }
}

/// Picked photos copied to files, in the order they were picked, and how many couldn't be read
/// (one still in iCloud that won't download, say).
struct PickedImages: Sendable, Equatable {
    var files: [URL]
    var unreadable = 0
}

@MainActor
func loadPickedImages(_ items: [PhotosPickerItem]) async -> PickedImages {
    var picked = PickedImages(files: [])
    for item in items {
        if let file = try? await item.loadTransferable(type: PickedImageFile.self) {
            picked.files.append(file.url)
        } else {
            picked.unreadable += 1
        }
    }
    return picked
}
