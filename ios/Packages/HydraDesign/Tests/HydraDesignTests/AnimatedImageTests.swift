import Foundation
import ImageIO
import Synchronization
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import HydraDesign

// MARK: - Synthetic animations

/// A GIF written by ImageIO: one solid frame per `delays` entry, coloured from `colors` in turn.
func gifData(
    delays: [Double],
    colors: [UIColor] = [.red, .green, .blue],
    size: CGSize = CGSize(width: 8, height: 4)
) -> Data {
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, delays.count, nil)!
    CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for (index, delay) in delays.enumerated() {
        CGImageDestinationAddImage(
            destination,
            solidImage(colors[index % colors.count], size: size),
            [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary
        )
    }
    #expect(CGImageDestinationFinalize(destination))
    return data as Data
}

private func solidImage(_ color: UIColor, size: CGSize) -> CGImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
        color.setFill()
        context.fill(CGRect(origin: .zero, size: size))
    }.cgImage!
}

/// The red, green and blue of the pixel in the middle of `image`, 0–255.
private func centreColour(_ image: CGImage) -> [Int] {
    var pixel = [UInt8](repeating: 0, count: 4)
    let context = CGContext(
        data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.draw(image, in: CGRect(x: -CGFloat(image.width) / 2 + 0.5, y: -CGFloat(image.height) / 2 + 0.5, width: CGFloat(image.width), height: CGFloat(image.height)))
    return pixel.prefix(3).map(Int.init)
}

/// Serves fixed bytes per URL and counts the downloads.
private final class BytesFetcher: RemoteImageFetching {
    private let bytes: [String: Data]
    private let log = Mutex<[String]>([])

    init(_ bytes: [String: Data]) {
        self.bytes = bytes
    }

    var count: Int { log.withLock { $0.count } }

    func data(from url: URL) async throws -> (Data, URLResponse) {
        log.withLock { $0.append(url.absoluteString) }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)!
        return (bytes[url.absoluteString] ?? Data(), response)
    }
}

private func near(_ lhs: [Double], _ rhs: [Double], tolerance: Double = 0.001) -> Bool {
    lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { abs($0 - $1) < tolerance }
}

// MARK: - Decoding

@Suite struct AnimatedImageDecodingTests {
    @Test func countsTheFramesOfAnAnimation() {
        #expect(AnimatedImageDecoding.frameCount(gifData(delays: [0.1, 0.1, 0.1])) == 3)
        #expect(AnimatedImageDecoding.frameCount(gifData(delays: [0.1])) == 1)
        #expect(AnimatedImageDecoding.frameCount(pngData()) == 1)
        #expect(AnimatedImageDecoding.frameCount(Data("not an image".utf8)) == 0)
    }

    @Test func readsEachFramesDelayAndClampsTheShortOnes() throws {
        let animation = try #require(AnimatedImageDecoding.decode(gifData(delays: [0.05, 0.01, 0.02, 0.5, 0.03]), longSide: 100, budget: .max))
        // 0.01 s and 0.02 s play at 0.1 s, as in browsers; 0.03 s is kept.
        #expect(near(animation.delays, [0.05, 0.1, 0.1, 0.5, 0.03]))
        #expect(abs(animation.duration - 0.78) < 0.001)
    }

    @Test func theClampTakesTwentyMillisecondsOrLess() {
        #expect(AnimatedImageDecoding.clampedDelay(nil) == 0.1)
        #expect(AnimatedImageDecoding.clampedDelay(0) == 0.1)
        #expect(AnimatedImageDecoding.clampedDelay(-1) == 0.1)
        #expect(AnimatedImageDecoding.clampedDelay(.nan) == 0.1)
        #expect(AnimatedImageDecoding.clampedDelay(0.02) == 0.1)
        #expect(AnimatedImageDecoding.clampedDelay(0.0199999995) == 0.1)
        #expect(AnimatedImageDecoding.clampedDelay(0.021) == 0.021)
        #expect(AnimatedImageDecoding.clampedDelay(1.5) == 1.5)
    }

    @Test func webPAndHEIFDelaysComeFromTheirOwnDictionaries() {
        let webP = kCGImagePropertyWebPDictionary as String
        let unclamped = kCGImagePropertyWebPUnclampedDelayTime as String
        let clamped = kCGImagePropertyWebPDelayTime as String
        #expect(AnimatedImageDecoding.delay(frameProperties: [webP: [unclamped: 0.04, clamped: 0.1]]) == 0.04)
        #expect(AnimatedImageDecoding.delay(frameProperties: [webP: [clamped: 0.07]]) == 0.07)
        #expect(AnimatedImageDecoding.delay(frameProperties: [webP: [unclamped: 0.01, clamped: 0.1]]) == 0.1)
        let heics = kCGImagePropertyHEICSDictionary as String
        #expect(AnimatedImageDecoding.delay(frameProperties: [heics: [kCGImagePropertyHEICSUnclampedDelayTime as String: 0.25]]) == 0.25)
        #expect(AnimatedImageDecoding.delay(frameProperties: [:]) == 0.1)
    }

    @Test func decodesEveryFrameInOrderAtTheSizeAskedFor() throws {
        let data = gifData(delays: [0.1, 0.1, 0.1], size: CGSize(width: 200, height: 100))
        let animation = try #require(AnimatedImageDecoding.decode(data, longSide: 50, budget: .max))
        #expect(animation.frames.count == 3)
        #expect(animation.frames.allSatisfy { $0.width == 50 && $0.height == 25 })
        #expect(animation.sourcePixelSize == CGSize(width: 200, height: 100))
        #expect(animation.aspectRatio == 2)
        #expect(animation.longSide == 50)
        #expect(animation.cost == animation.frames.reduce(0) { $0 + $1.bytesPerRow * $1.height })
        // Red, green, blue: each frame is its own picture, not the first one repeated.
        let colours = animation.frames.map(centreColour)
        #expect(colours[0][0] > 200 && colours[0][1] < 60)
        #expect(colours[1][1] > 200 && colours[1][0] < 60)
        #expect(colours[2][2] > 200 && colours[2][0] < 60)
    }

    @Test func neverDecodesLargerThanThePicture() throws {
        let animation = try #require(AnimatedImageDecoding.decode(gifData(delays: [0.1, 0.1], size: CGSize(width: 40, height: 20)), longSide: 1000, budget: .max))
        #expect(animation.frames[0].width == 40)
        #expect(animation.longSide == 40)
        #expect(animation.covers(5000))
    }

    @Test func shrinksTheFramesToFitTheBudget() throws {
        // Four 200×100 frames cost 320 000 bytes; a quarter of that fits at half the size.
        let data = gifData(delays: [0.1, 0.1, 0.1, 0.1], size: CGSize(width: 200, height: 100))
        #expect(AnimatedImageDecoding.longSide(200, fitting: 80_000, frameCount: 4, source: CGSize(width: 200, height: 100)) == 100)
        let animation = try #require(AnimatedImageDecoding.decode(data, longSide: 200, budget: 80_000))
        #expect(animation.frames.allSatisfy { $0.width <= 100 })
        // It was decoded for 200 px, so a view that size doesn't decode it again.
        #expect(animation.longSide == 200)
        #expect(animation.covers(200))
    }

    @Test func aStillIsNotAnAnimation() {
        #expect(AnimatedImageDecoding.decode(gifData(delays: [0.1]), longSide: 100, budget: .max) == nil)
        #expect(AnimatedImageDecoding.decode(pngData(), longSide: 100, budget: .max) == nil)
        #expect(AnimatedImageDecoding.decode(Data("nope".utf8), longSide: 100, budget: .max) == nil)
    }

    @Test func framesCoverTheViewAsItsContentModeDrawsThem() {
        let source = CGSize(width: 400, height: 200)
        let box = CGSize(width: 100, height: 100)
        // Filling a square crops the sides: 100 px tall makes 200 px wide, rounded up to 256.
        #expect(AnimatedImageDecoding.longSide(source: source, box: box, contentMode: .fill) == 256)
        // Fitting a square: 100 px wide, rounded up to 128.
        #expect(AnimatedImageDecoding.longSide(source: source, box: box, contentMode: .fit) == 128)
        #expect(AnimatedImageDecoding.longSide(source: source, box: CGSize(width: 2000, height: 2000), contentMode: .fit) == 400)
        #expect(AnimatedImageDecoding.longSide(source: source, box: .zero, contentMode: .fill) == 400)
    }
}

// MARK: - Loader

@Suite struct AnimatedImageLoaderTests {
    private let url = "https://cdn.example/badge.gif"

    @Test func anAnimationLoadsAsItsFirstFrameThenAsFrames() async throws {
        let fetcher = BytesFetcher([url: gifData(delays: [0.1, 0.2, 0.3], size: CGSize(width: 64, height: 32))])
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let request = try #require(RemoteImageRequest(url))

        let still = try await loader.image(for: request)
        #expect(still.size == CGSize(width: 64, height: 32))
        #expect(loader.isAnimated(request))
        #expect(loader.cachedAnimation(for: request) == nil)

        let animation = try #require(try await loader.animation(for: request, longSide: 32))
        #expect(animation.frames.count == 3)
        #expect(animation.frames[0].width == 32)
        #expect(near(animation.delays, [0.1, 0.2, 0.3]))
        #expect(loader.cachedAnimation(for: request) === animation)

        // A smaller view reuses those frames; a bigger one decodes again, from the bytes on disk.
        #expect(try await loader.animation(for: request, longSide: 16) === animation)
        let larger = try #require(try await loader.animation(for: request, longSide: 64))
        #expect(larger !== animation)
        #expect(larger.frames[0].width == 64)
        #expect(loader.cachedAnimation(for: request) === larger)
        #expect(fetcher.count == 1)
    }

    @Test func aStillPictureHasNoAnimation() async throws {
        let fetcher = BytesFetcher(["https://cdn.example/cover.png": pngData()])
        let loader = RemoteImageLoader(memory: RemoteImageMemoryCache(), disk: FakeDisk(), fetcher: fetcher)
        let request = try #require(RemoteImageRequest("https://cdn.example/cover.png"))
        _ = try await loader.image(for: request)
        #expect(!loader.isAnimated(request))
        #expect(try await loader.animation(for: request, longSide: 64) == nil)
        #expect(loader.cachedAnimation(for: request) == nil)
    }

    @Test func aStillKeepsTheFirstFrameUnderItsOwnKey() async throws {
        let fetcher = BytesFetcher([url: gifData(delays: [0.1, 0.1, 0.1])])
        let memory = RemoteImageMemoryCache()
        let loader = RemoteImageLoader(memory: memory, disk: FakeDisk(), fetcher: fetcher)
        let still = try #require(RemoteImageRequest(url, still: true))
        let playing = try #require(RemoteImageRequest(url))

        _ = try await loader.image(for: still)
        #expect(memory.image(forKey: url + "#still") != nil)
        #expect(memory.image(forKey: url) == nil)
        #expect(loader.cachedImage(for: playing) == nil)
        // A still never plays, though the bytes hold an animation.
        #expect(!loader.isAnimated(still))
        #expect(loader.isAnimated(playing))
        #expect(try await loader.animation(for: still, longSide: 64) == nil)
        #expect(loader.cachedAnimation(for: still) == nil)

        // Both share the bytes on disk: the playing view downloads nothing.
        _ = try await loader.image(for: playing)
        #expect(try await loader.animation(for: playing, longSide: 64) != nil)
        #expect(fetcher.count == 1)
    }

    @Test func aStillIsCachedAsTheURLWithStill() throws {
        let still = try #require(RemoteImageRequest(url, still: true))
        let playing = try #require(RemoteImageRequest(url))
        #expect(still.memoryKey == url + "#still")
        #expect(playing.memoryKey == url)
        #expect(still.key == url)
        #expect(still != playing)
        #expect(RemoteImageRequest("https://cdn.example/b.gif?sig=1", cacheKey: "k", still: true)?.memoryKey == "k#still")
        // The disk keeps one copy of the bytes for both.
        #expect(URLCacheImageStore.urlRequest(for: still).url == URLCacheImageStore.urlRequest(for: playing).url)
    }

    @MainActor @Test func stillHoldsForEveryURLOfAView() {
        let requests = RemoteImage<Color, EmptyView>.requests("https://a.example/1.gif", cacheKey: nil, still: true, fallbackURLs: ["https://a.example/2.gif"])
        #expect(requests.map(\.memoryKey) == ["https://a.example/1.gif#still", "https://a.example/2.gif#still"])
        #expect(RemoteImage<Color, EmptyView>.requests("https://a.example/1.gif", cacheKey: nil, fallbackURLs: []).map(\.still) == [false])
    }
}

// MARK: - Memory

@Suite struct AnimatedMemoryCacheTests {
    private func animation() -> RemoteAnimatedImage {
        AnimatedImageDecoding.decode(gifData(delays: [0.1, 0.1, 0.1], size: CGSize(width: 10, height: 10)), longSide: 10, budget: .max)!
    }

    @Test func animationsEvictLeastRecentlyUsedUnderTheirOwnBudget() {
        let a = animation()
        let cache = RemoteImageMemoryCache(costLimit: 1_000_000, animatedCostLimit: a.cost * 2)
        #expect(cache.animationBudget == a.cost)
        let still = UIImage(data: pngData(side: 10))!
        cache.insert(still, forKey: "cover")
        cache.insert(a, forKey: "a")
        cache.insert(animation(), forKey: "b")
        _ = cache.animation(forKey: "a")
        cache.insert(animation(), forKey: "c")
        #expect(cache.animation(forKey: "a") === a)
        #expect(cache.animation(forKey: "b") == nil)
        #expect(cache.animation(forKey: "c") != nil)
        // Stills are kept apart: the animations' budget doesn't touch them.
        #expect(cache.image(forKey: "cover") != nil)
        #expect(cache.animation(forKey: "cover") == nil)
    }

    @Test func skipsAnAnimationLargerThanTheBudget() {
        let cache = RemoteImageMemoryCache(costLimit: 1_000_000, animatedCostLimit: 16)
        cache.insert(animation(), forKey: "big")
        #expect(cache.animation(forKey: "big") == nil)
    }

    @Test func removeAllEmptiesBoth() {
        let cache = RemoteImageMemoryCache()
        cache.insert(UIImage(data: pngData())!, forKey: "still")
        cache.insert(animation(), forKey: "animation")
        cache.removeAll()
        #expect(cache.image(forKey: "still") == nil)
        #expect(cache.animation(forKey: "animation") == nil)
    }
}

// MARK: - Playing

@MainActor @Suite struct AnimatedFrameViewTests {
    private func animation(delays: [Double]) -> RemoteAnimatedImage {
        let frame = solidImage(.red, size: CGSize(width: 4, height: 4))
        return RemoteAnimatedImage(frames: delays.map { _ in frame }, delays: delays, sourcePixelSize: CGSize(width: 4, height: 4), longSide: 4)
    }

    @Test func eachFrameShowsForItsOwnDelay() throws {
        let keyframes = try #require(AnimatedFrameView.keyframes(for: animation(delays: [0.1, 0.3, 0.6])))
        #expect(near(keyframes.keyTimes?.map(\.doubleValue) ?? [], [0, 0.1, 0.4, 1]))
        #expect(keyframes.values?.count == 3)
        #expect(abs(keyframes.duration - 1) < 0.0001)
        #expect(keyframes.calculationMode == .discrete)
        #expect(keyframes.repeatCount == .infinity)
        #expect(!keyframes.isRemovedOnCompletion)
    }

    @Test func oneFrameDoesNotAnimate() {
        #expect(AnimatedFrameView.keyframes(for: animation(delays: [0.1])) == nil)
    }

    @Test func showsTheFirstFrameAndPlaysOnlyInAWindow() {
        let view = AnimatedFrameView()
        view.play(animation(delays: [0.1, 0.1]))
        #expect(view.image != nil)
        #expect(view.layer.animation(forKey: AnimatedFrameView.animationKey) == nil)
    }
}
