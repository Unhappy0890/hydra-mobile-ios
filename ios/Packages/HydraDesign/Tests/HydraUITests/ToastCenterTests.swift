import CoreGraphics
import Testing
@testable import HydraUI

@MainActor @Suite struct ToastCenterTests {
    /// Records what VoiceOver would read.
    private final class Announcements {
        var messages: [String] = []
    }

    @MainActor private final class Counter {
        var count = 0
    }

    private func center(hold: Duration = .seconds(60)) -> (ToastCenter, Announcements) {
        let announcements = Announcements()
        return (ToastCenter(hold: hold) { announcements.messages.append($0) }, announcements)
    }

    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    @Test func aNewToastReplacesTheOneShowingAndEachIsAnnounced() {
        let (center, announcements) = center()
        center.show(Toast("Added to your library"))
        let second = Toast("Removed from your library")
        center.action(second)
        #expect(center.toast?.id == second.id)
        #expect(announcements.messages == ["Added to your library", "Removed from your library"])
    }

    @Test func aToastLeavesAfterItsHold() async {
        let (center, _) = center(hold: .milliseconds(30))
        center.show(Toast("Saved"))
        #expect(center.toast != nil)
        #expect(await eventually { center.toast == nil })
    }

    /// The replaced toast's timer must not take the new one with it.
    @Test func anEarlierToastsTimerLeavesANewerOneUp() async throws {
        let (center, _) = center(hold: .milliseconds(150))
        center.show(Toast("First"))
        try await Task.sleep(for: .milliseconds(100))
        let second = Toast("Second")
        center.show(second)
        try await Task.sleep(for: .milliseconds(90))
        #expect(center.toast?.id == second.id)
        #expect(await eventually { center.toast == nil })
    }

    @Test func dismissingAReplacedToastDoesNothing() {
        let (center, _) = center()
        let first = Toast("First")
        center.show(first)
        let second = Toast("Second")
        center.show(second)
        center.dismiss(first.id)
        #expect(center.toast?.id == second.id)
        center.dismiss(second.id)
        #expect(center.toast == nil)
    }

    @Test func theActionRunsOnceAndHidesTheToast() {
        let (center, _) = center()
        let undone = Counter()
        let toast = Toast("Added", action: Toast.Action("Undo") { undone.count += 1 })
        center.show(toast)
        center.performAction(of: toast.id)
        center.performAction(of: toast.id)
        #expect(undone.count == 1)
        #expect(center.toast == nil)
    }

    /// The toast's window lets everything through but the toast, so sheets under it still work.
    @Test func onlyTheToastTakesTouches() {
        let (center, _) = center()
        let frame = CGRect(x: 16, y: 700, width: 370, height: 52)
        #expect(!center.accepts(CGPoint(x: 100, y: 720)), "no toast yet")
        center.show(Toast("Saved"))
        center.setFrame(frame)
        #expect(center.accepts(CGPoint(x: 100, y: 720)))
        #expect(!center.accepts(CGPoint(x: 100, y: 400)))
        #expect(!center.accepts(CGPoint(x: 8, y: 720)))
        center.dismiss(center.toast!.id)
        #expect(!center.accepts(CGPoint(x: 100, y: 720)), "leaving: touches go through")
    }
}
