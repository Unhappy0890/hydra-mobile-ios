import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// An animation decoded for display: every frame ready to draw, and how long each shows.
///
/// Android plays GIFs and animated WebPs wherever Coil loads them: `core/designsystem` adds
/// `coil-gif`, whose decoder Coil registers through ServiceLoader, so badges, avatars, profile
/// banners and chat pictures move. Only the friend row's banner asks for a still
/// (`FriendsScreen.kt:893`), which is `RemoteImageRequest.still` here. `RemoteImage` plays these
/// through `AnimatedImageView`, on a loop, as Coil does.
public final class RemoteAnimatedImage: Sendable {
    /// The frames, at most `longSide` pixels on their longest side.
    public let frames: [CGImage]
    /// Seconds each frame shows, after the minimum-delay clamp.
    public let delays: [TimeInterval]
    /// The picture's own size in pixels, so the animation lays out exactly like its still.
    public let sourcePixelSize: CGSize
    /// The longest side, in pixels, the frames were decoded for. They're smaller when all of them
    /// wouldn't fit the memory budget at that size.
    public let longSide: Int
    /// Bytes of every decoded frame: what it costs in memory.
    public let cost: Int

    public init(frames: [CGImage], delays: [TimeInterval], sourcePixelSize: CGSize, longSide: Int) {
        self.frames = frames
        self.delays = delays
        self.sourcePixelSize = sourcePixelSize
        self.longSide = longSide
        cost = frames.reduce(0) { $0 + $1.bytesPerRow * $1.height }
    }

    /// One loop, in seconds.
    public var duration: TimeInterval { delays.reduce(0, +) }

    /// Width over height, as the still draws.
    public var aspectRatio: CGFloat {
        sourcePixelSize.height > 0 ? sourcePixelSize.width / sourcePixelSize.height : 1
    }

    /// Whether these frames are sharp enough for a view that wants `longSide` pixels.
    public func covers(_ longSide: Int) -> Bool {
        self.longSide >= min(longSide, Int(max(sourcePixelSize.width, sourcePixelSize.height)))
    }
}

/// ImageIO decoding for `RemoteAnimatedImage`.
enum AnimatedImageDecoding {
    /// What Android plays: coil-gif's `AnimatedImageDecoder` takes GIF, animated WebP and, from
    /// Android 11, HEIF sequences. Anything else, APNG included, shows its first frame there and here.
    static let animatedTypes: Set<String> = [UTType.gif.identifier, UTType.webP.identifier, "public.heics"]

    /// Frames in `data` when it's one of `animatedTypes`; 1 for any other picture, 0 for bytes
    /// ImageIO can't read.
    static func frameCount(_ data: Data) -> Int {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return 0 }
        return frameCount(source)
    }

    static func frameCount(_ source: CGImageSource) -> Int {
        guard let type = CGImageSourceGetType(source) as String?, animatedTypes.contains(type) else {
            return CGImageSourceGetCount(source) > 0 ? 1 : 0
        }
        return CGImageSourceGetCount(source)
    }

    /// Browsers' rule, which GIF authors count on: a delay of 0.02 s or less, or none, plays at
    /// 0.1 s. Delays are compared in whole milliseconds, as files store them.
    static func clampedDelay(_ seconds: Double?) -> TimeInterval {
        guard let seconds, seconds.isFinite, (seconds * 1000).rounded() > 20 else { return 0.1 }
        return seconds
    }

    /// How long a frame with these ImageIO properties shows: the file's own delay (ImageIO's
    /// unclamped value, else its clamped one), then `clampedDelay`.
    static func delay(frameProperties properties: [String: Any]) -> TimeInterval {
        let keys: [(dictionary: CFString, unclamped: CFString, clamped: CFString)] = [
            (kCGImagePropertyGIFDictionary, kCGImagePropertyGIFUnclampedDelayTime, kCGImagePropertyGIFDelayTime),
            (kCGImagePropertyWebPDictionary, kCGImagePropertyWebPUnclampedDelayTime, kCGImagePropertyWebPDelayTime),
            (kCGImagePropertyHEICSDictionary, kCGImagePropertyHEICSUnclampedDelayTime, kCGImagePropertyHEICSDelayTime),
        ]
        for key in keys {
            guard let format = properties[key.dictionary as String] as? [String: Any] else { continue }
            let seconds = (format[key.unclamped as String] as? NSNumber) ?? (format[key.clamped as String] as? NSNumber)
            return clampedDelay(seconds?.doubleValue)
        }
        return clampedDelay(nil)
    }

    /// The longest side, in pixels, to decode a `source`-sized picture at so it still covers a
    /// `box` (pixels) drawn with `contentMode`: filling it for `.fill`, inside it for `.fit`. Rounded
    /// up to 64 px so small layout changes reuse one decode, and never more than the source.
    static func longSide(source: CGSize, box: CGSize, contentMode: ContentMode) -> Int {
        let sourceLongSide = max(source.width, source.height)
        guard source.width > 0, source.height > 0, box.width > 0, box.height > 0 else { return Int(sourceLongSide) }
        let scaleX = box.width / source.width
        let scaleY = box.height / source.height
        let scale = contentMode == .fill ? max(scaleX, scaleY) : min(scaleX, scaleY)
        let needed = ((sourceLongSide * scale) / 64).rounded(.up) * 64
        return Int(min(needed, sourceLongSide))
    }

    /// `longSide`, shrunk until `frameCount` frames of a `source`-sized picture fit in `budget` bytes.
    static func longSide(_ longSide: Int, fitting budget: Int, frameCount: Int, source: CGSize) -> Int {
        let sourceLongSide = max(source.width, source.height)
        guard sourceLongSide > 0, frameCount > 0, longSide > 0 else { return longSide }
        let scale = Double(longSide) / sourceLongSide
        let total = (source.width * scale) * (source.height * scale) * 4 * Double(frameCount)
        guard total > Double(max(budget, 0)) else { return longSide }
        return max(1, Int((Double(longSide) * (Double(max(budget, 0)) / total).squareRoot()).rounded(.down)))
    }

    /// Every frame of the animation in `data`, decoded upright at most `longSide` pixels on the
    /// long side, and smaller still when that wouldn't fit `budget` bytes. Nil for a still, for bytes
    /// ImageIO can't read, or when the task is cancelled.
    static func decode(_ data: Data, longSide: Int, budget: Int) -> RemoteAnimatedImage? {
        // The source keeps no decoded frames of its own: the copies made below are the only ones.
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let count = frameCount(source)
        guard count > 1, let size = pixelSize(source) else { return nil }
        let sourceLongSide = Int(max(size.width, size.height))
        let target = min(max(longSide, 1), sourceLongSide)
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.longSide(target, fitting: budget, frameCount: count, source: size),
        ] as CFDictionary
        var frames: [CGImage] = []
        var delays: [TimeInterval] = []
        frames.reserveCapacity(count)
        delays.reserveCapacity(count)
        for index in 0..<count {
            if Task.isCancelled { return nil }
            // A frame ImageIO can't read (a cut-off download) is skipped, as browsers do.
            guard let frame = CGImageSourceCreateThumbnailAtIndex(source, index, options) else { continue }
            frames.append(frame)
            delays.append(delay(frameProperties: CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any] ?? [:]))
        }
        guard frames.count > 1 else { return nil }
        return RemoteAnimatedImage(frames: frames, delays: delays, sourcePixelSize: size, longSide: target)
    }

    /// The picture's upright size in pixels, as `UIImage(data:)` reports it for the still.
    static func pixelSize(_ source: CGImageSource) -> CGSize? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
              let width = (properties[kCGImagePropertyPixelWidth as String] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight as String] as? NSNumber)?.doubleValue,
              width > 0, height > 0
        else { return nil }
        // EXIF orientations 5 to 8 turn the picture a quarter.
        let orientation = (properties[kCGImagePropertyOrientation as String] as? NSNumber)?.intValue ?? 1
        return orientation >= 5 ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }
}
