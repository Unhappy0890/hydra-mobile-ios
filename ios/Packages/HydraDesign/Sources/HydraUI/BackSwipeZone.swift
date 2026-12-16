import UIKit

/// The strip along the leading edge that belongs to the system's back swipe. Android keeps its
/// gesture zone along the edge for Back, so content only sees drags that start inside the screen;
/// sideways content swipes here (chat's swipe to reply, the profile's tab swipe) don't begin in it,
/// so a back swipe from the edge always goes back, however fast or far it runs.
public enum BackSwipeZone {
    /// How far in from the leading edge a drag is left to back.
    public static let width: CGFloat = 20

    /// Whether a drag that started at `x` (window coordinates) in a window `windowWidth` wide
    /// started in the zone. Right to left, the leading edge is the right one.
    public static func contains(x: CGFloat, windowWidth: CGFloat, rightToLeft: Bool) -> Bool {
        rightToLeft ? x >= windowWidth - width : x <= width
    }
}

extension UIPanGestureRecognizer {
    /// Whether this pan's touch came down in `BackSwipeZone`. For `gestureRecognizerShouldBegin`:
    /// where it started is where it is now less how far it has moved.
    @MainActor
    public var startedInBackSwipeZone: Bool {
        guard let window = view?.window else { return false }
        let now = location(in: nil)
        let moved = translation(in: nil)
        return BackSwipeZone.contains(
            x: now.x - moved.x,
            windowWidth: window.bounds.width,
            rightToLeft: window.effectiveUserInterfaceLayoutDirection == .rightToLeft
        )
    }
}

/// How a sideways content swipe and the navigation controller's back swipes take turns, so chat's
/// swipe to reply and the profile's tab swipe follow the same rule. Call these from the swipe's
/// `UIGestureRecognizerDelegate`.
@MainActor
public enum BackSwipeOrder {
    /// For `gestureRecognizer(_:shouldBeRequiredToFailBy:)`: iOS 26's full-width back swipe
    /// (`interactiveContentPopGestureRecognizer`) waits for the content swipe, and takes the drag
    /// when the content swipe declines it. Without this it neither waits nor takes over.
    public static func contentBackSwipeWaits(for swipe: UIGestureRecognizer, other: UIGestureRecognizer) -> Bool {
        other === navigationController(of: swipe)?.interactiveContentPopGestureRecognizer
    }

    /// For `gestureRecognizer(_:shouldRequireFailureOf:)`: the content swipe waits for the edge
    /// back swipe.
    public static func waitsForEdgeBackSwipe(_ swipe: UIGestureRecognizer, other: UIGestureRecognizer) -> Bool {
        other === navigationController(of: swipe)?.interactivePopGestureRecognizer
    }

    private static func navigationController(of recognizer: UIGestureRecognizer) -> UINavigationController? {
        var responder: UIResponder? = recognizer.view
        while let next = responder {
            if let navigation = next as? UINavigationController { return navigation }
            responder = next.next
        }
        return nil
    }
}
