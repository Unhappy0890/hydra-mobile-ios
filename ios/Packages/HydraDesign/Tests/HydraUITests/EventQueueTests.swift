import Testing
@testable import HydraUI

@MainActor
@Suite struct EventQueueTests {
    /// The lost-toast bug: a screen's `.task` ends when it disappears, and with one shared
    /// `AsyncStream` every later event went nowhere.
    @Test func aScreenThatCameBackStillGetsEvents() async {
        let queue = EventQueue<Int>()
        let first = Task { @MainActor in
            var got: [Int] = []
            for await event in queue.stream() { got.append(event); if got.count == 1 { break } }
            return got
        }
        await Task.yield()
        queue.send(1)
        #expect(await first.value == [1])
        await settle()

        queue.send(2) // nobody listens: held
        #expect(queue.hasPending)
        let second = Task { @MainActor in
            var got: [Int] = []
            for await event in queue.stream() { got.append(event); if got.count == 2 { break } }
            return got
        }
        await Task.yield()
        queue.send(3)
        #expect(await second.value == [2, 3])
    }

    @Test func cancellingTheListenerHoldsLaterEvents() async {
        let queue = EventQueue<String>()
        let listening = Task { @MainActor in for await _ in queue.stream() {} }
        await Task.yield()
        listening.cancel()
        await settle()
        queue.send("saved")
        #expect(queue.hasPending)
        var iterator = queue.stream().makeAsyncIterator()
        #expect(await iterator.next() == "saved")
        #expect(!queue.hasPending)
    }

    @Test func aNewListenerReplacesTheOldOne() async {
        let queue = EventQueue<Int>()
        let old = queue.stream()
        var current = queue.stream().makeAsyncIterator()
        queue.send(7)
        var oldIterator = old.makeAsyncIterator()
        #expect(await oldIterator.next() == nil)
        #expect(await current.next() == 7)
    }

    private func settle() async {
        for _ in 0..<5 { await Task.yield() }
    }
}
