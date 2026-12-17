import SwiftUI

// Android's SharedAvatar.kt. Compose flies the avatar itself to the next screen's avatar (a shared
// element). iOS's counterpart is the zoom navigation transition: the pushed screen grows out of the
// tapped avatar and shrinks back into it on return, and the interactive back swipe follows the
// finger. The source marks itself with `sharedAvatar(_:)`; the screen it opens applies
// `sharedAvatarDestination(_:)`. Both need `\.sharedTransitionNamespace`, which the app shell
// provides per navigation stack; without it they do nothing, like Android outside its scope.

/// Ids of the shared transitions, Android's `rememberSharedContentState` keys.
public enum SharedTransitionID {
    public static func avatar(_ userId: String) -> String { "avatar-\(userId)" }
    public static let searchHeader = "search-header"
}

extension View {
    /// Zooms the screen this avatar opens out of it, and back on return. Use it once per user per
    /// screen, and never inside a sheet or alert: they are separate windows. Nil does nothing.
    public func sharedAvatar(_ userId: String?) -> some View {
        modifier(SharedTransitionSource(id: userId.map(SharedTransitionID.avatar)))
    }

    /// The screen side of `sharedAvatar(_:)`: apply it to the root of the screen `userId`'s avatar
    /// opens (the profile), inside its `navigationDestination`.
    public func sharedAvatarDestination(_ userId: String) -> some View {
        modifier(SharedTransitionDestination(id: SharedTransitionID.avatar(userId)))
    }

    /// Android's `sharedSearchHeader`: the search screen grows out of the search field that opens it.
    public func sharedSearchHeader() -> some View {
        modifier(SharedTransitionSource(id: SharedTransitionID.searchHeader))
    }

    /// The search screen's side of `sharedSearchHeader()`.
    public func sharedSearchHeaderDestination() -> some View {
        modifier(SharedTransitionDestination(id: SharedTransitionID.searchHeader))
    }
}

private struct SharedTransitionSource: ViewModifier {
    let id: String?
    @Environment(\.sharedTransitionNamespace) private var namespace

    func body(content: Content) -> some View {
        if let id, let namespace {
            content.matchedTransitionSource(id: id, in: namespace)
        } else {
            content
        }
    }
}

private struct SharedTransitionDestination: ViewModifier {
    let id: String
    @Environment(\.sharedTransitionNamespace) private var namespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if let namespace, !reduceMotion {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}
