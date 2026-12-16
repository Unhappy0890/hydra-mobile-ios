import Testing
@testable import HydraData

@Suite struct NetworkMonitorTests {
    private let online = ValueBroadcast(true)
    private let unmetered = ValueBroadcast(false)

    private func apply(satisfied: Bool, expensive: Bool = false, constrained: Bool = false) {
        PathNetworkMonitor.apply(satisfied: satisfied, expensive: expensive, constrained: constrained, online: online, unmetered: unmetered)
    }

    @Test func wifiIsOnlineAndUnmetered() {
        apply(satisfied: true)
        #expect(online.value)
        #expect(unmetered.value)
    }

    @Test func cellularAndLowDataModeAreMetered() {
        apply(satisfied: true, expensive: true)
        #expect(online.value)
        #expect(!unmetered.value)
        apply(satisfied: true, constrained: true)
        #expect(!unmetered.value)
    }

    @Test func noPathIsOfflineAndMetered() {
        apply(satisfied: false)
        #expect(!online.value)
        #expect(!unmetered.value)
    }

    @Test func onlyChangesArePublished() async {
        var updates = online.stream().makeAsyncIterator()
        #expect(await updates.next() == true)
        apply(satisfied: true)
        apply(satisfied: false)
        // The repeated `true` was dropped: the next value is the change.
        #expect(await updates.next() == false)
    }

    @Test func comingBackOnlineRunsTheBlock() async throws {
        let network = TestNetwork(online: false)
        let runs = ValueBroadcast(0)
        let watcher = Task {
            await network.whenBackOnline { runs.update { $0 += 1 } }
        }
        // The replayed current value doesn't count.
        try await Task.sleep(for: .milliseconds(50))
        #expect(runs.value == 0)
        network.online.send(true)
        try await waitUntil { runs.value == 1 }
        network.online.send(false)
        network.online.send(true)
        try await waitUntil { runs.value == 2 }
        watcher.cancel()
    }
}
