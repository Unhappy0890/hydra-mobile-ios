import CoreGraphics
import Foundation
import HydraModel
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import HydraData

/// `ImageIOChatImagePreparer` on images drawn here: sizes, orientation, the JPEG budget and GIFs.
@Suite final class ChatImagesTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "chat-images-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    private var output: URL { folder.appending(path: "prepared", directoryHint: .isDirectory) }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func preparer(stillMaxBytes: Int64 = ChatImageLimits.stillMaxBytes) -> ImageIOChatImagePreparer {
        ImageIOChatImagePreparer(directory: output, stillMaxBytes: stillMaxBytes)
    }

    // MARK: Drawing and reading images

    private func canvas(_ width: Int, _ height: Int) -> CGContext {
        CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
    }

    /// Writes an image drawn by `draw` as `name` (its extension unrelated to `type` when asked).
    @discardableResult
    private func write(
        _ name: String,
        width: Int,
        height: Int,
        type: UTType = .png,
        properties: [CFString: Any] = [:],
        frames: Int = 1,
        draw: (CGContext) -> Void = { $0.setFillColor(red: 0.2, green: 0.6, blue: 0.4, alpha: 1); $0.fill(CGRect(x: 0, y: 0, width: 4_096, height: 4_096)) }
    ) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let context = canvas(width, height)
        draw(context)
        let image = try #require(context.makeImage())
        let url = folder.appending(path: name)
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, frames, nil))
        for _ in 0..<frames {
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        }
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    /// Seeded noise, which JPEG can't squeeze much.
    private func noise(_ context: CGContext) {
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return }
        var seed: UInt32 = 12_345
        for index in 0..<(context.bytesPerRow * context.height) {
            seed = seed &* 1_103_515_245 &+ 12_345
            data[index] = index % 4 == 3 ? 255 : UInt8(truncatingIfNeeded: seed >> 16)
        }
    }

    private struct Pixels {
        let width: Int
        let height: Int
        let rgba: [UInt8]

        /// The colour at `x`, `y`, counted from the top left.
        func at(_ x: Int, _ y: Int) -> (red: Int, green: Int, blue: Int) {
            let index = (y * width + x) * 4
            return (Int(rgba[index]), Int(rgba[index + 1]), Int(rgba[index + 2]))
        }
    }

    private func pixels(_ path: String) throws -> Pixels {
        let source = try #require(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var rgba = [UInt8](repeating: 0, count: image.width * image.height * 4)
        rgba.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress,
                width: image.width,
                height: image.height,
                bitsPerComponent: 8,
                bytesPerRow: image.width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return Pixels(width: image.width, height: image.height, rgba: rgba)
    }

    private func properties(_ path: String) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    private func fileSize(_ path: String) throws -> Int64 {
        try #require((try FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value)
    }

    private func failure(_ uri: String, _ preparer: ImageIOChatImagePreparer? = nil) async -> ChatImageError? {
        do {
            _ = try await (preparer ?? self.preparer()).prepare(uri: uri)
            return nil
        } catch let failure as ChatImageFailure {
            return failure.error
        } catch {
            Issue.record("Unexpected \(error)")
            return nil
        }
    }

    // MARK: Stills

    @Test func aLargeStillIsScaledToItsLongestSideAsAJPEG() async throws {
        let source = try write("wide.png", width: 4_000, height: 3_000)

        let image = try await preparer().prepare(uri: source.path)

        #expect(image.contentType == "image/jpeg")
        #expect((image.width, image.height) == (1_568, 1_176))
        #expect(image.path.hasPrefix(output.path))
        #expect(image.path.hasSuffix("\(image.id).jpg"))
        #expect(image.id == image.id.lowercased())
        #expect(try fileSize(image.path) == image.bytes)
        let sent = try pixels(image.path)
        #expect((sent.width, sent.height) == (1_568, 1_176))
        #expect(try properties(image.path)[kCGImagePropertyOrientation] == nil)
    }

    @Test func aSmallStillKeepsItsSize() async throws {
        let source = try write("small.png", width: 300, height: 200)

        let image = try await preparer().prepare(uri: source.absoluteString)

        #expect((image.width, image.height) == (300, 200))
        #expect(try pixels(image.path).width == 300)
    }

    @Test func aPhotoIsTurnedTheWayTheCameraHeldIt() async throws {
        // Stored on its side: left half red, right half blue. EXIF 6 turns it a quarter clockwise,
        // so upright it's tall, red on top.
        let source = try write("sideways.jpg", width: 400, height: 200, type: .jpeg, properties: [kCGImagePropertyOrientation: 6]) { context in
            context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
            context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            context.fill(CGRect(x: 200, y: 0, width: 200, height: 200))
        }

        let image = try await preparer().prepare(uri: source.path)

        #expect((image.width, image.height) == (200, 400))
        let sent = try pixels(image.path)
        #expect((sent.width, sent.height) == (200, 400))
        let top = sent.at(100, 50)
        let bottom = sent.at(100, 350)
        #expect(top.red > 200 && top.blue < 60)
        #expect(bottom.blue > 200 && bottom.red < 60)
        // The turn is drawn in, so nothing turns it again.
        #expect(try properties(image.path)[kCGImagePropertyOrientation] == nil)
    }

    @Test func aTallSidewaysPhotoIsScaledByItsUprightSize() async throws {
        let source = try write("tall.jpg", width: 3_000, height: 2_000, type: .jpeg, properties: [kCGImagePropertyOrientation: 8])

        let image = try await preparer().prepare(uri: source.path)

        #expect((image.width, image.height) == (1_045, 1_568))
    }

    @Test func transparencyLandsOnTheChatBackground() async throws {
        let source = try write("clear.png", width: 64, height: 64) { context in
            context.clear(CGRect(x: 0, y: 0, width: 64, height: 64))
        }

        let image = try await preparer().prepare(uri: source.path)

        let pixel = try pixels(image.path).at(32, 32)
        #expect(abs(pixel.red - 0x12) <= 3 && abs(pixel.green - 0x12) <= 3 && abs(pixel.blue - 0x12) <= 3)
    }

    @Test func metadataIsLeftBehind() async throws {
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 38.7, kCGImagePropertyGPSLatitudeRef: "N"]
        let source = try write("located.jpg", width: 200, height: 100, type: .jpeg, properties: [kCGImagePropertyGPSDictionary: gps])
        #expect(try properties(source.path)[kCGImagePropertyGPSDictionary] != nil)

        let image = try await preparer().prepare(uri: source.path)

        #expect(try properties(image.path)[kCGImagePropertyGPSDictionary] == nil)
    }

    @Test func aStillOverTheBudgetDropsQualityThenGivesUp() async throws {
        let source = try write("noise.png", width: 800, height: 800, draw: noise)
        let best = try await preparer().prepare(uri: source.path)

        // Just under what quality 85 needs: a lower quality fits.
        let squeezed = try await preparer(stillMaxBytes: best.bytes - 1).prepare(uri: source.path)
        #expect(squeezed.bytes < best.bytes)
        #expect((squeezed.width, squeezed.height) == (800, 800))

        // Nothing fits: not even quality 50.
        #expect(await failure(source.path, preparer(stillMaxBytes: 1_000)) == .tooLarge)
    }

    @Test func aFileWithoutAnExtensionIsTypedByItsContents() async throws {
        let source = try write("no-extension", width: 120, height: 80)

        let image = try await preparer().prepare(uri: source.path)

        #expect(image.contentType == "image/jpeg")
        #expect((image.width, image.height) == (120, 80))
    }

    // MARK: GIFs

    @Test func aGifGoesAsItIs() async throws {
        let source = try write("loop.gif", width: 90, height: 60, type: .gif, frames: 2)

        let image = try await preparer().prepare(uri: source.path)

        #expect(image.contentType == "image/gif")
        #expect((image.width, image.height) == (90, 60))
        #expect(image.path.hasSuffix(".gif"))
        #expect(try Data(contentsOf: URL(fileURLWithPath: image.path)) == Data(contentsOf: source))
        #expect(image.bytes == (try fileSize(source.path)))
    }

    @Test func aGifOverEightMegabytesIsRefused() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = folder.appending(path: "huge.gif")
        try Data(count: Int(ChatImageLimits.gifMaxBytes) + 1).write(to: source)

        #expect(await failure(source.path) == .gifTooLarge)
    }

    // MARK: Refusals

    @Test func onlyPickedImageFilesAreAccepted() async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let text = folder.appending(path: "notes.txt")
        try Data("hello".utf8).write(to: text)
        let garbage = folder.appending(path: "broken.jpg")
        try Data("not an image".utf8).write(to: garbage)

        #expect(await failure(text.path) == .unsupported)
        #expect(await failure("https://example.com/cat.jpg") == .unsupported)
        #expect(await failure("") == .unsupported)
        #expect(await failure(garbage.path) == .unreadable)
        #expect(await failure(folder.appending(path: "missing.jpg").path) == .unreadable)
    }

    // MARK: Housekeeping

    @Test func discardingAndClearingDeleteThePreparedCopies() async throws {
        let source = try write("a.png", width: 50, height: 50)
        let preparer = preparer()
        let first = try await preparer.prepare(uri: source.path)
        let second = try await preparer.prepare(uri: source.path)
        #expect(first.id != second.id)

        preparer.discard(image: first)
        #expect(!FileManager.default.fileExists(atPath: first.path))
        #expect(FileManager.default.fileExists(atPath: second.path))

        preparer.clear()
        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test func aPickSaysWhyAnImageWasLeftOut() async throws {
        let source = try write("a.png", width: 50, height: 50)
        let preparer = preparer()
        let held = try await preparer.prepare(uri: source.path)

        let pick = try await preparer.pick(uris: [source.path, "notes.txt"], held: [held])

        #expect(pick.images.count == 1)
        #expect(pick.error == .unsupported)
    }

    @Test func sizesFitTheLongestSide() {
        #expect(fitWithin(width: 4_000, height: 3_000, maxSide: 1_568) == (1_568, 1_176))
        #expect(fitWithin(width: 1_568, height: 1_568, maxSide: 1_568) == (1_568, 1_568))
        #expect(fitWithin(width: 100, height: 50, maxSide: 1_568) == (100, 50))
        #expect(fitWithin(width: 10_000, height: 1, maxSide: 1_568) == (1_568, 1))
        #expect(ImageIOChatImagePreparer.sampleSize(width: 8_000, height: 6_000) == 4)
        #expect(ImageIOChatImagePreparer.sampleSize(width: 3_000, height: 2_000) == 1)
        #expect(ImageIOChatImagePreparer.sampleSize(width: 12_544, height: 100) == 8)
    }
}
