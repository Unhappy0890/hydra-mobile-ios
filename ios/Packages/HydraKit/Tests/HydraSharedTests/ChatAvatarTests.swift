import CoreGraphics
import Foundation
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers
@testable import HydraShared

@Suite struct ChatAvatarTests {
    private let api = URL(string: "https://api.example/")!
    private let withPicture = ChatSender(id: "k3j2h1g0", name: "Nova Star", avatarUrl: "https://cdn.example/nova.png")
    private let withoutPicture = ChatSender(id: "k3j2h1g0", name: "Nova Star", avatarUrl: nil)

    private func picture(for sender: ChatSender, _ answer: AvatarServer.Answer) async -> CGImage? {
        await ChatAvatar.picture(for: sender, apiURL: api, session: AvatarServer.session { _ in answer })
    }

    @Test func theFriendsPictureIsDrawnScaledDown() async throws {
        let picture = try #require(await picture(for: withPicture, .body(photo(width: 1200, height: 600))))
        #expect(picture.width == 360)
        #expect(picture.height == 180)
        let drawn = try #require(ChatAvatar.draw(withPicture, picture: picture))
        #expect(drawn.width == ChatAvatar.side && drawn.height == ChatAvatar.side)
        #expect(pixel(of: drawn, x: 0, y: 0) == [255, 0, 0, 255])
    }

    @Test func aFriendWithoutAPictureGetsTheGeneratedOne() async throws {
        let asked = Mutex<[URL]>([])
        let session = AvatarServer.session { request in
            asked.withLock { $0.append(request.url!) }
            return .body(pixelAvatar)
        }
        let picture = try #require(await ChatAvatar.picture(for: withoutPicture, apiURL: api, session: session))
        #expect(asked.withLock { $0 } == [URL(string: "https://api.example/avatars?seed=k3j2h1g0")!])
        #expect(picture.width == 11)
        let drawn = try #require(ChatAvatar.draw(withoutPicture, picture: picture))
        #expect(pixel(of: drawn, x: 90, y: 24) == [242, 242, 242, 255])
        #expect(pixel(of: drawn, x: 90, y: 155) == [12, 12, 12, 255])
    }

    @Test func aFailedDownloadHasNoPicture() async {
        #expect(await picture(for: withPicture, .status(404)) == nil)
        #expect(await picture(for: withPicture, .failure) == nil)
    }

    @Test func somethingElseThanAnImageHasNoPicture() async {
        #expect(await picture(for: withPicture, .body(Data("<html>Not found</html>".utf8))) == nil)
        #expect(await picture(for: withPicture, .body(Data())) == nil)
        #expect(await picture(for: withPicture, .body(Data("<svg viewBox=\"0 0 24 24\"><path fill=\"#ffffff\" d=\"M1 2l3 4\"/></svg>".utf8))) == nil)
    }

    @Test func aDownloadOverTheLimitIsDropped() async {
        let image = photo(width: 20, height: 20)
        let atLimit = image + Data(count: ChatAvatar.maxBytes - image.count)
        #expect(await picture(for: withPicture, .body(atLimit)) != nil)
        #expect(await picture(for: withPicture, .body(atLimit + Data(count: 1))) == nil)
    }

    @Test func anImageWithTooManyPixelsIsDropped() {
        #expect(ChatAvatar.decode(photo(width: 4000, height: 4000)) != nil)
        #expect(ChatAvatar.decode(photo(width: 4001, height: 4000)) == nil)
        #expect(ChatAvatar.decode(photo(width: 1000, height: 1000, type: .gif)) != nil)
        #expect(ChatAvatar.decode(photo(width: 1001, height: 1000, type: .gif)) == nil)
    }

    @Test func aNarrowPictureStaysSmall() throws {
        let tall = try #require(ChatAvatar.decode(photo(width: 200, height: 80_000)))
        #expect(tall.height == ChatAvatar.maxLongSide && tall.width <= ChatAvatar.side)
        let wide = try #require(ChatAvatar.decode(photo(width: 80_000, height: 200)))
        #expect(wide.width == ChatAvatar.maxLongSide && wide.height <= ChatAvatar.side)
    }

    @Test func aSmallPhotoIsSmoothed() throws {
        let context = try #require(ChatAvatar.bitmap(width: 100, height: 100))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 50, height: 100))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
        context.fill(CGRect(x: 50, y: 0, width: 50, height: 100))
        let drawn = try #require(ChatAvatar.draw(withPicture, picture: context.makeImage()))
        #expect(allPixels(of: drawn).contains { $0[0] > 0 && $0[2] > 0 })
    }

    @Test func aSlowDownloadIsDroppedAfterTwoSeconds() async {
        let started = ContinuousClock.now
        #expect(await picture(for: withPicture, .hang) == nil)
        let waited = ContinuousClock.now - started
        #expect(waited > .seconds(1.5) && waited < .seconds(5))
    }

    @Test func initialsStandInForThePicture() async throws {
        let session = AvatarServer.session { _ in .status(404) }
        let png = try #require(await ChatAvatar.png(for: withPicture, apiURL: api, session: session))
        let drawn = try #require(ChatAvatar.decode(png))
        let background = AvatarRules.color(userId: withPicture.id)
        let corner = pixel(of: drawn, x: 2, y: 2)
        #expect(corner == [UInt8(background >> 16 & 0xFF), UInt8(background >> 8 & 0xFF), UInt8(background & 0xFF), 255])
        #expect(allPixels(of: drawn).contains { $0 != corner })
    }
}

private func photo(width: Int, height: Int, type: UTType = .png) -> Data {
    let context = ChatAvatar.bitmap(width: width, height: height)!
    context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}

private let pixelAvatar = Data("""
<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 11 11" shape-rendering="crispEdges">\
<rect width="11" height="11" fill="#0c0c0c"/><path fill="#f2f2f2" d="M5 1h1v1h-1zM1 4h1v1h-1z"/></svg>
""".utf8)

private func allPixels(of image: CGImage) -> [[UInt8]] {
    let context = ChatAvatar.bitmap(width: image.width, height: image.height)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    let bytes = context.data!.assumingMemoryBound(to: UInt8.self)
    return (0..<image.height).flatMap { y in
        (0..<image.width).map { x in (0..<4).map { bytes[y * context.bytesPerRow + x * 4 + $0] } }
    }
}

private func pixel(of image: CGImage, x: Int, y: Int) -> [UInt8] {
    allPixels(of: image)[y * image.width + x]
}

private final class AvatarServer: URLProtocol, @unchecked Sendable {
    enum Answer { case body(Data), status(Int), failure, hang }

    private static let handlers = Mutex<[String: @Sendable (URLRequest) -> Answer]>([:])

    static func session(_ handler: @escaping @Sendable (URLRequest) -> Answer) -> URLSession {
        let key = UUID().uuidString
        handlers.withLock { $0[key] = handler }
        let configuration = ChatAvatar.configuration()
        configuration.protocolClasses = [AvatarServer.self]
        configuration.httpAdditionalHeaders = ["X-Stub": key]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let handler = Self.handlers.withLock { $0[request.value(forHTTPHeaderField: "X-Stub") ?? ""] }
        switch handler?(request) {
        case let .body(data): respond(200, data)
        case let .status(status): respond(status, Data())
        case .failure, nil: client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
        case .hang: break
        }
    }

    private func respond(_ status: Int, _ data: Data) {
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
