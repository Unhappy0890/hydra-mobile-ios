#if DEBUG
import UIKit

/// `-HydraOpen shell.scrollToEnd` (Debug only): scrolls the screen's main scroll view to its end, to
/// screenshot what rests on the bottom of a screen (its last row, the offline banner). The biggest
/// vertical scroll view on screen in the app's window is the screen's.
@MainActor
enum DebugScroll {
    static func toEnd() {
        let windows = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }
        guard let window = windows.first else { return }
        let candidates = scrollViews(in: window).compactMap { view -> (UIScrollView, CGFloat)? in
            guard view.contentSize.height > view.bounds.height, !view.isHidden, view.alpha > 0 else { return nil }
            let visible = view.convert(view.bounds, to: window).intersection(window.bounds)
            return visible.isNull ? nil : (view, visible.width * visible.height)
        }
        guard let target = candidates.max(by: { $0.1 < $1.1 })?.0 else { return }
        let end = target.contentSize.height + target.adjustedContentInset.bottom - target.bounds.height
        target.setContentOffset(CGPoint(x: target.contentOffset.x, y: max(-target.adjustedContentInset.top, end)), animated: false)
    }

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        view.subviews.flatMap { subview in
            (subview as? UIScrollView).map { [$0] + scrollViews(in: $0) } ?? scrollViews(in: subview)
        }
    }
}
#endif
