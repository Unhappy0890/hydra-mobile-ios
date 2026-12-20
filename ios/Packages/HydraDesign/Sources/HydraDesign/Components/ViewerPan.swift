import SwiftUI
import UIKit

public struct ViewerPan: UIGestureRecognizerRepresentable {
    private let enabled: Bool
    private let zoomed: Bool
    private let onChanged: @MainActor (CGSize) -> Void
    private let onEnded: @MainActor (_ translation: CGSize, _ projected: CGSize?) -> Void

    public init(
        enabled: Bool = true,
        zoomed: Bool,
        onChanged: @escaping @MainActor (CGSize) -> Void,
        onEnded: @escaping @MainActor (_ translation: CGSize, _ projected: CGSize?) -> Void
    ) {
        self.enabled = enabled
        self.zoomed = zoomed
        self.onChanged = onChanged
        self.onEnded = onEnded
    }

    public func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    public func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    public func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        recognizer.isEnabled = enabled
        context.coordinator.zoomed = zoomed
    }

    public func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translation = CGSize(recognizer.translation(in: recognizer.view))
        switch recognizer.state {
        case .changed:
            onChanged(translation)
        case .ended:
            onEnded(translation, FullscreenViewerMath.projectedEnd(translation: translation, velocity: CGSize(recognizer.velocity(in: recognizer.view))))
        case .cancelled, .failed:
            onEnded(translation, nil)
        default:
            break
        }
    }

    @MainActor
    public final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var zoomed = false

        public func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let heading = pan.heading
            return FullscreenViewerMath.panBegins(zoomed: zoomed, dx: heading.x, dy: heading.y)
        }

        public func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard let pager = other.view as? UIScrollView else { return false }
            return other === pager.panGestureRecognizer
        }
    }
}

extension UIPanGestureRecognizer {
    public static let minimumHeadingSpeed: CGFloat = 1

    @MainActor
    public var heading: CGPoint {
        let velocity = velocity(in: view)
        let speed = abs(velocity.x) + abs(velocity.y)
        return speed > Self.minimumHeadingSpeed ? velocity : translation(in: view)
    }
}

private extension CGSize {
    init(_ point: CGPoint) {
        self.init(width: point.x, height: point.y)
    }
}
