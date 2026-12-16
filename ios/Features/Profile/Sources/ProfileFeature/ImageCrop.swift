import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers
import HydraDesign

/// The size a cropped picture is saved at.
struct CropSpec: Equatable, Sendable {
    let outputWidth: Int
    let outputHeight: Int

    var aspect: CGFloat { CGFloat(outputWidth) / CGFloat(outputHeight) }

    static let avatar = CropSpec(outputWidth: 512, outputHeight: 512)
    static let banner = CropSpec(outputWidth: 1600, outputHeight: 400)
}

struct CroppedImage: Sendable {
    let bytes: Data
    let mimeType: String
}

/// The crop stage's arithmetic, kept pure for tests. Offsets are the image's top-left corner
/// relative to the frame's, so they're never positive; scales are points per image pixel.
enum CropMath {
    static let maxZoom: CGFloat = 5
    static let decodeMaxSide: CGFloat = 2048
    static let jpegQuality: CGFloat = 0.9

    /// The crop window: as large as fits the stage less `margin` on each side, centred.
    static func frame(stage: CGSize, margin: CGFloat, aspect: CGFloat) -> CGRect {
        let width = max(min(stage.width - margin * 2, (stage.height - margin * 2) * aspect), 1)
        let height = width / aspect
        return CGRect(x: (stage.width - width) / 2, y: (stage.height - height) / 2, width: width, height: height)
    }

    /// The smallest scale at which the image still covers the frame.
    static func minScale(frame: CGSize, image: CGSize) -> CGFloat {
        guard image.width > 0, image.height > 0 else { return 1 }
        return max(frame.width / image.width, frame.height / image.height)
    }

    /// The image centred in the frame at `scale`.
    static func centered(frame: CGSize, image: CGSize, scale: CGFloat) -> CGSize {
        CGSize(width: (frame.width - image.width * scale) / 2, height: (frame.height - image.height * scale) / 2)
    }

    /// `offset` moved back so the image still covers the frame.
    static func clamped(_ offset: CGSize, frame: CGSize, image: CGSize, scale: CGFloat) -> CGSize {
        CGSize(
            width: min(max(offset.width, min(frame.width - image.width * scale, 0)), 0),
            height: min(max(offset.height, min(frame.height - image.height * scale, 0)), 0)
        )
    }

    /// A pinch around `anchor` (in frame coordinates) from `scale` to `next`, plus a pan.
    static func zoomed(_ offset: CGSize, scale: CGFloat, next: CGFloat, anchor: CGPoint, pan: CGSize) -> CGSize {
        let ratio = next / scale
        return CGSize(
            width: (offset.width - anchor.x) * ratio + anchor.x + pan.width,
            height: (offset.height - anchor.y) * ratio + anchor.y + pan.height
        )
    }

    /// The part of the image inside the frame, in image pixels.
    static func area(offset: CGSize, scale: CGFloat, frame: CGSize) -> CGRect {
        CGRect(x: -offset.width / scale, y: -offset.height / scale, width: frame.width / scale, height: frame.height / scale)
    }

    /// `area` rounded to whole pixels inside an image `size` big.
    static func pixelRect(_ area: CGRect, in size: CGSize) -> CGRect {
        let left = min(max(area.minX.rounded(), 0), max(size.width - 1, 0))
        let top = min(max(area.minY.rounded(), 0), max(size.height - 1, 0))
        let width = min(max(area.width.rounded(), 1), size.width - left)
        let height = min(max(area.height.rounded(), 1), size.height - top)
        return CGRect(x: left, y: top, width: width, height: height)
    }
}

/// The picked picture, upright and at most 2048 pixels on its long side; nil when it can't be read.
func decodeForCrop(_ data: Data) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceShouldCacheImmediately: true,
        kCGImageSourceThumbnailMaxPixelSize: CropMath.decodeMaxSide,
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
}

/// `area` of `image`, scaled to `spec`: a PNG when the picture has transparency, else a JPEG.
func cropImage(_ image: CGImage, area: CGRect, spec: CropSpec) -> CroppedImage? {
    let rect = CropMath.pixelRect(area, in: CGSize(width: image.width, height: image.height))
    guard let region = image.cropping(to: rect) else { return nil }
    let png = region.hasAlpha
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = !png
    let size = CGSize(width: spec.outputWidth, height: spec.outputHeight)
    let scaled = UIGraphicsImageRenderer(size: size, format: format).image { _ in
        UIImage(cgImage: region).draw(in: CGRect(origin: .zero, size: size))
    }
    let bytes = png ? scaled.pngData() : scaled.jpegData(compressionQuality: CropMath.jpegQuality)
    return bytes.map { CroppedImage(bytes: $0, mimeType: png ? "image/png" : "image/jpeg") }
}

extension CGImage {
    var hasAlpha: Bool {
        switch alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast: true
        default: false
        }
    }
}

/// Full-screen crop: drag the picture into place and pinch to resize it inside the frame.
struct ImageCropView: View {
    let image: CGImage
    let spec: CropSpec
    let title: String
    let onApply: @MainActor (CroppedImage) -> Void
    let onFailed: @MainActor () -> Void
    let onDismiss: @MainActor () -> Void

    @State private var stage: CGSize = .zero
    @State private var scale: CGFloat = 0
    @State private var offset: CGSize = .zero
    @State private var baseScale: CGFloat = 0
    @State private var baseOffset: CGSize = .zero
    @State private var applying = false

    private var imageSize: CGSize { CGSize(width: image.width, height: image.height) }
    private var frame: CGRect { CropMath.frame(stage: stage, margin: 24, aspect: spec.aspect) }
    private var minScale: CGFloat { CropMath.minScale(frame: frame.size, image: imageSize) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(HydraFont.titleMedium)
                .foregroundStyle(HydraColors.muted)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 24)
                .padding(.top, 16)
            Text("Drag the image to reposition it, then pinch to resize it.")
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .padding(.horizontal, 24)
                .padding(.top, 4)
            cropStage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 12) {
                Button { onDismiss() } label: { Text("Cancel").frame(maxWidth: .infinity) }
                    .hydraButton(.outline)
                Button(action: apply) { Text("Apply").frame(maxWidth: .infinity) }
                    .hydraButton(.primary)
                    .disabled(applying || scale <= 0)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .background(HydraColors.background)
    }

    private var cropStage: some View {
        GeometryReader { proxy in
            let frame = frame
            let shown = scale > 0 ? scale : minScale
            ZStack(alignment: .topLeading) {
                Image(uiImage: UIImage(cgImage: image))
                    .resizable()
                    .frame(width: imageSize.width * shown, height: imageSize.height * shown)
                    .offset(x: frame.minX + offset.width, y: frame.minY + offset.height)
                    .accessibilityHidden(true)
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: proxy.size))
                    path.addRoundedRect(in: frame, cornerSize: CGSize(width: HydraRadius.medium, height: HydraRadius.medium))
                }
                .fill(Color.black.opacity(0.6), style: FillStyle(eoFill: true))
                RoundedRectangle(cornerRadius: HydraRadius.medium, style: .continuous)
                    .stroke(Color.white.opacity(0.8), lineWidth: 1)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .contentShape(.rect)
            .clipped()
            .gesture(transform)
            .onChange(of: proxy.size, initial: true) { _, size in reset(stage: size) }
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityZoomAction { action in
                zoom(to: scale * (action.direction == .zoomIn ? 1.5 : 1 / 1.5), anchor: CGPoint(x: frame.width / 2, y: frame.height / 2))
            }
        }
    }

    private var transform: some Gesture {
        SimultaneousGesture(MagnifyGesture(), DragGesture(minimumDistance: 0))
            .onChanged { value in
                let next = min(max(baseScale * (value.first?.magnification ?? 1), minScale), minScale * CropMath.maxZoom)
                let start = value.first?.startLocation ?? CGPoint(x: frame.midX, y: frame.midY)
                let anchor = CGPoint(x: start.x - frame.minX, y: start.y - frame.minY)
                let moved = CropMath.zoomed(baseOffset, scale: baseScale, next: next, anchor: anchor, pan: value.second?.translation ?? .zero)
                scale = next
                offset = CropMath.clamped(moved, frame: frame.size, image: imageSize, scale: next)
            }
            .onEnded { _ in
                baseScale = scale
                baseOffset = offset
            }
    }

    private func zoom(to target: CGFloat, anchor: CGPoint) {
        let next = min(max(target, minScale), minScale * CropMath.maxZoom)
        let moved = CropMath.zoomed(offset, scale: scale, next: next, anchor: anchor, pan: .zero)
        scale = next
        offset = CropMath.clamped(moved, frame: frame.size, image: imageSize, scale: next)
        baseScale = scale
        baseOffset = offset
    }

    /// A new stage size starts over: the image covering the frame, centred.
    private func reset(stage size: CGSize) {
        stage = size
        let start = minScale
        scale = start
        offset = CropMath.centered(frame: frame.size, image: imageSize, scale: start)
        baseScale = scale
        baseOffset = offset
    }

    private func apply() {
        guard scale > 0 else { return }
        applying = true
        let area = CropMath.area(offset: offset, scale: scale, frame: frame.size)
        let image = image
        let spec = spec
        Task {
            let cropped = await Task.detached(priority: .userInitiated) { cropImage(image, area: area, spec: spec) }.value
            if let cropped { onApply(cropped) } else { onFailed() }
        }
    }
}

#Preview("Crop a banner") {
    let size = CGSize(width: 1200, height: 800)
    let picture = UIGraphicsImageRenderer(size: size).image { context in
        UIColor(red: 0.11, green: 0.29, blue: 0.32, alpha: 1).setFill()
        context.fill(CGRect(origin: .zero, size: size))
        UIColor(red: 0.04, green: 0.12, blue: 0.14, alpha: 1).setFill()
        context.fill(CGRect(x: 0, y: 400, width: 1200, height: 400))
    }
    if let image = picture.cgImage {
        ImageCropView(image: image, spec: .banner, title: "Adjust banner", onApply: { _ in }, onFailed: {}, onDismiss: {})
            .preferredColorScheme(.dark)
    }
}
