import Foundation
import HydraNetwork

// Port of Android's `PresignedUpload.kt`.

extension HTTPClient {
    /// PUTs `bytes` to a presigned storage URL. The request goes out unsigned (it targets another
    /// host, so `HTTPClient` leaves the Hydra Bearer token off) and throws `APIError.http` for a non-2xx answer.
    func putPresigned(url: String, bytes: Data, mimeType: String) async throws {
        let request = HTTPRequest(.put, url, body: bytes, headers: ["Content-Type": mimeType], baseURL: environment.apiURL)
        try await send(request)
    }
}
