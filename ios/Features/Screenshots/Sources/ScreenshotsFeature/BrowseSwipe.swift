import SwiftUI
import UIKit
import HydraUI

struct BrowseSwipe: UIGestureRecognizerRepresentable {
    let hasPrevious: Bool
    let hasNext: Bool
    let onStep: @MainActor (Int) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.hasPrevious = hasPrevious
        context.coordinator.hasNext = hasNext
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .ended else { return }
        let translation = recognizer.translation(in: recognizer.view)
        if let step = BrowseSwipeRule.step(dx: translation.x) { onStep(step) }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var hasPrevious = false
        var hasNext = false

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer, !pan.startedInBackSwipeZone else { return false }
            let velocity = pan.velocity(in: pan.view)
            let heading = abs(velocity.x) + abs(velocity.y) > 1 ? velocity : pan.translation(in: pan.view)
            return BrowseSwipeRule.begins(vx: heading.x, vy: heading.y, hasPrevious: hasPrevious, hasNext: hasNext)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            BackSwipeOrder.contentBackSwipeWaits(for: recognizer, other: other)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            BackSwipeOrder.waitsForEdgeBackSwipe(recognizer, other: other)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            guard let page = other.view as? UIScrollView else { return false }
            return other === page.panGestureRecognizer
        }
    }
}

enum BrowseSwipeRule {
    static let distance: CGFloat = 64

    static func begins(vx: CGFloat, vy: CGFloat, hasPrevious: Bool, hasNext: Bool) -> Bool {
        guard abs(vx) > abs(vy), vx != 0 else { return false }
        return vx > 0 ? hasPrevious : hasNext
    }

    static func step(dx: CGFloat) -> Int? {
        if dx > distance { return -1 }
        if dx < -distance { return 1 }
        return nil
    }
}
