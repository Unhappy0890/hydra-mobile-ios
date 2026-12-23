import Foundation
import HydraNetwork
import HydraShared

/// What an endpoint put on the wire.
struct SentRequest: Sendable {
    let method: String
    let path: String
    let query: String?
    let body: String?
    let authorization: String?
}

/// Answers every request with `response` and remembers what was sent, the MockWebServer
/// `takeRequest()` of these tests.
final class EndpointRecorder: @unchecked Sendable {
    let api: HydraAPI
    let client: HTTPClient

    init(status: Int = 200, response: String = "{}", environment: HydraEnvironment = .staging) {
        let recorder = Box()
        let session = StubURLProtocol.session { request in
            recorder.record(request)
            return (status, Data(response.utf8))
        }
        let client = HTTPClient(environment: environment, session: session)
        self.client = client
        self.api = HydraAPI(client: client)
        self.box = recorder
    }

    private let box: Box

    /// The only request sent; fails the test when there were none or several.
    var request: SentRequest {
        let all = box.all
        precondition(all.count == 1, "expected one request, got \(all.count)")
        return all[0]
    }

    final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var sent: [SentRequest] = []

        func record(_ request: URLRequest) {
            let url = request.url
            let body = request.httpBody ?? request.httpBodyStream.map(Self.read)
            let entry = SentRequest(
                method: request.httpMethod ?? "",
                path: url?.path ?? "",
                query: url?.query,
                body: body.map { String(decoding: $0, as: UTF8.self) },
                authorization: request.value(forHTTPHeaderField: "Authorization")
            )
            lock.withLock { sent.append(entry) }
        }

        var all: [SentRequest] { lock.withLock { sent } }

        private static func read(_ stream: InputStream) -> Data {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            return data
        }
    }
}
