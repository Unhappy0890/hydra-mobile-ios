import Foundation
import HydraNetwork

/// Answers requests from a handler instead of the network; the MockWebServer of these tests.
/// Each test gets its own `URLSession` keyed by a token, so tests run in parallel safely.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) throws -> (Int, Data)
    typealias HeaderHandler = @Sendable (URLRequest) throws -> (Int, Data, [String: String])

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handlers: [String: HeaderHandler] = [:]

    static func session(_ handler: @escaping Handler) -> URLSession {
        sessionWithHeaders { request in
            let (status, data) = try handler(request)
            return (status, data, [:])
        }
    }

    /// Like `session`, for answers that carry response headers.
    static func sessionWithHeaders(_ handler: @escaping HeaderHandler) -> URLSession {
        let token = UUID().uuidString
        lock.withLock { handlers[token] = handler }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.httpAdditionalHeaders = ["X-Stub-Token": token]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let token = request.value(forHTTPHeaderField: "X-Stub-Token") ?? ""
        let handler = Self.lock.withLock { Self.handlers[token] }
        do {
            guard let handler else { throw URLError(.unsupportedURL) }
            let (status, data, headers) = try handler(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

/// Loads a JSON fixture copied from Android's test resources.
func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

import Testing
