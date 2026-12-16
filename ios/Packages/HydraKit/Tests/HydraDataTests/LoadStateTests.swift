import Foundation
import Testing
@testable import HydraData
import HydraNetwork

@Suite struct LoadStateTests {
    @Test func notFoundCoversRepositoryAndApiErrors() {
        #expect(LoadState<Int>.failed(NotFoundError("gone")).isNotFound)
        #expect(LoadState<Int>.failed(APIError.http(status: 404, body: Data())).isNotFound)
        #expect(!LoadState<Int>.failed(APIError.offline).isNotFound)
        #expect(LoadState<Int>.failed(APIError.offline).isOffline)
    }

    @Test func attemptSwallowsFailuresButNotCancellation() async throws {
        let value: Int? = try await attempt { throw APIError.offline }
        #expect(value == nil)
        await #expect(throws: CancellationError.self) {
            let _: Int? = try await attempt { throw CancellationError() }
        }
    }
}
