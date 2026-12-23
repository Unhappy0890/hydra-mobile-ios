import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ChatAvatar {
    static let side = 180
    static let maxBytes = 5 << 20
    static let timeout: TimeInterval = 2
    static let maxLongSide = 4 * side
    private static let maxStreamedPixels = 16_000_000
    private static let maxWebPPixels = 2_500_000
    private static let maxOtherPixels = 1_000_000
    private static let initialsScale = 0.34

    public static let session = URLSession(configuration: configuration())

    static func configuration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForResource = timeout
        return configuration
    }

    public static func png(for sender: ChatSender, apiURL: URL, session: URLSession = session) async -> Data? {
        let picture = await picture(for: sender, apiURL: apiURL, session: session)
        return draw(sender, picture: picture).flatMap(png)
    }

    static func picture(for sender: ChatSender, apiURL: URL, session: URLSession) async -> CGImage? {
        guard let url = URL(string: AvatarRules.imageUrl(userId: sender.id, avatarUrl: sender.avatarUrl, apiURL: apiURL)),
              let data = try? await download(url, session: session) else { return nil }
        return decode(data) ?? PixelAvatar.image(svg: data)
    }

    private static func download(_ url: URL, session: URLSession) async throws -> Data {
        let (bytes, response) = try await session.bytes(from: url)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        guard response.expectedContentLength <= maxBytes else { throw URLError(.dataLengthExceedsMaximum) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < maxBytes else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return data
    }

    static func decode(_ data: Data) -> CGImage? {
        let uncached = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, uncached),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, uncached) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= maxPixels(of: source) / height else { return nil }
        let longSide = (Double(side) * Double(max(width, height)) / Double(min(width, height))).rounded(.up)
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(longSide, Double(maxLongSide)),
        ] as CFDictionary)
    }

    private static func maxPixels(of source: CGImageSource) -> Int {
        switch (CGImageSourceGetType(source) as String?).flatMap({ UTType($0) }) {
        case .jpeg, .png: maxStreamedPixels
        case .webP: maxWebPPixels
        default: maxOtherPixels
        }
    }

    static func draw(_ sender: ChatSender, picture: CGImage?) -> CGImage? {
        guard let context = bitmap(width: side, height: side) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let background = AvatarRules.color(userId: sender.id)
        context.setFillColor(color(background))
        context.fill(bounds)
        if let picture {
            context.interpolationQuality = picture.width <= PixelAvatar.maxGrid ? .none : .high
            context.draw(picture, in: fill(bounds, width: picture.width, height: picture.height))
        } else {
            drawInitials(AvatarRules.initials(sender.name), color: color(AvatarRules.textColor(on: background)), in: context)
        }
        return context.makeImage()
    }

    private static func fill(_ bounds: CGRect, width: Int, height: Int) -> CGRect {
        let scale = max(bounds.width / Double(width), bounds.height / Double(height))
        let size = CGSize(width: Double(width) * scale, height: Double(height) * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }

    private static func drawInitials(_ initials: String, color: CGColor, in context: CGContext) {
        guard let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, Double(side) * initialsScale, nil) else { return }
        let text = NSAttributedString(string: initials, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ])
        let line = CTLineCreateWithAttributedString(text)
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let width = CTLineGetTypographicBounds(line, &ascent, &descent, nil)
        context.textPosition = CGPoint(x: (Double(side) - width) / 2, y: (Double(side) - ascent + descent) / 2)
        CTLineDraw(line, context)
    }

    private static func png(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    static func color(_ hex: UInt32) -> CGColor {
        let (red, green, blue) = AvatarRules.components(hex)
        return CGColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }

    static func bitmap(width: Int, height: Int) -> CGContext? {
        CGColorSpace(name: CGColorSpace.sRGB).flatMap {
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: $0,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        }
    }
}
