import Testing
@testable import HydraData

@Suite struct ValueBroadcastTests {
    @Test func replaysCurrentValueThenChanges() async {
        let broadcast = ValueBroadcast(1)
        var iterator = broadcast.stream().makeAsyncIterator()
        #expect(await iterator.next() == 1)
        broadcast.send(2)
        #expect(await iterator.next() == 2)
        broadcast.update { $0 += 10 }
        #expect(await iterator.next() == 12)
        #expect(broadcast.value == 12)
    }

    @Test func lateSubscribersStartFromLatest() async {
        let broadcast = ValueBroadcast("a")
        broadcast.send("b")
        var iterator = broadcast.stream().makeAsyncIterator()
        #expect(await iterator.next() == "b")
    }

    @Test func equalValuesAreConflated() async {
        let broadcast = ValueBroadcast(1)
        var iterator = broadcast.stream().makeAsyncIterator()
        #expect(await iterator.next() == 1)
        broadcast.send(1)
        broadcast.update { $0 = 1 }
        broadcast.send(2)
        #expect(await iterator.next() == 2)
    }
}
