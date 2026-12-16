import SwiftUI
import UIKit

/// An image from a URL, Android's `NetworkImage` (Coil `AsyncImage`) for iOS: memory and disk
/// caches, shared downloads, a placeholder behind the image and a failure view, `contentMode`
/// and `alignment` for the crop, an optional fade-in, fallback URLs, and one retry after a
/// temporary failure. The load starts when the view appears and is cancelled when it disappears.
///
/// GIFs and animated WebPs play, as Coil plays them: the first frame shows as soon as it loads,
/// then the frames, decoded for the view's size, take over. `still` keeps the first frame.
///
/// Like a `Color`, it takes the size it's offered and crops or fits the image into it; give it a
/// frame or an aspect ratio.
///
/// ```swift
/// RemoteImage(game.coverUrl, accessibilityLabel: game.title)
///     .aspectRatio(2 / 3, contentMode: .fit)
///     .clipShape(.hydraRounded(HydraRadius.medium))
/// ```
public struct RemoteImage<Placeholder: View, Failure: View>: View {
    private let requests: [RemoteImageRequest]
    private let still: Bool
    private let accessibilityLabel: String?
    private let contentMode: ContentMode
    private let alignment: Alignment
    private let fadeIn: Bool
    private let loader: RemoteImageLoader
    private let retry: RemoteImageRetry
    private let onLoaded: (() -> Void)?
    private let placeholder: Placeholder
    private let failure: Failure

    @State private var loaded: Loaded?
    @State private var animation: LoadedAnimation?
    /// The space the image fills, in points: animations decode for it.
    @State private var boxSize: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    private struct Loaded {
        let requests: [RemoteImageRequest]
        /// The one that loaded; nil when all failed.
        let request: RemoteImageRequest?
        let image: UIImage?
    }

    private struct LoadedAnimation {
        let requests: [RemoteImageRequest]
        let image: RemoteAnimatedImage
    }

    /// What the frames decode for: the request that loaded, and the pixels it needs.
    private struct AnimationTarget: Hashable {
        let requests: [RemoteImageRequest]
        let request: RemoteImageRequest
        let longSide: Int
    }

    /// - Parameters:
    ///   - url: the image; nil or blank shows `failure`.
    ///   - fallbackURLs: tried in order when `url` fails (a game's cover → its icon).
    ///   - cacheKey: caches `url` under this key instead of the URL itself.
    ///   - still: show an animation's first frame instead of playing it, cached apart from the
    ///     animation (Android's friend row banner).
    ///   - accessibilityLabel: what VoiceOver says; nil hides the image from VoiceOver.
    ///   - onLoaded: called once the image shows.
    public init(
        _ url: String?,
        fallbackURLs: [String] = [],
        cacheKey: String? = nil,
        still: Bool = false,
        accessibilityLabel: String? = nil,
        contentMode: ContentMode = .fill,
        alignment: Alignment = .center,
        fadeIn: Bool = true,
        loader: RemoteImageLoader = .shared,
        retry: RemoteImageRetry = .standard,
        onLoaded: (() -> Void)? = nil,
        @ViewBuilder placeholder: () -> Placeholder,
        @ViewBuilder failure: () -> Failure
    ) {
        requests = RemoteImage.requests(url, cacheKey: cacheKey, still: still, fallbackURLs: fallbackURLs)
        self.still = still
        self.accessibilityLabel = accessibilityLabel
        self.contentMode = contentMode
        self.alignment = alignment
        self.fadeIn = fadeIn
        self.loader = loader
        self.retry = retry
        self.onLoaded = onLoaded
        self.placeholder = placeholder()
        self.failure = failure()
    }

    public var body: some View {
        let state = currentState
        let playing = currentAnimation
        Color.clear
            .overlay { placeholder }
            .overlay {
                if state.failed { failure.transition(.opacity) }
            }
            .overlay(alignment: alignment) {
                if let playing {
                    // Laid out as the still below: resizable, its own aspect ratio, `contentMode`.
                    AnimatedImageView(animation: playing)
                        .aspectRatio(playing.aspectRatio, contentMode: contentMode)
                        .transition(.opacity)
                } else if let image = state.image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .transition(.opacity)
                }
            }
            .clipped()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { boxSize = $0 }
            .task(id: requests) { await load() }
            .task(id: animationTarget) { await animate(animationTarget) }
            // Off screen, only the memory cache keeps the frames, under its budget.
            .onDisappear { animation = nil }
            .modifier(ImageAccessibility(label: accessibilityLabel))
    }

    /// What to draw now: the loaded image for these requests, else a memory hit on the first frame.
    private var currentState: (image: UIImage?, failed: Bool) {
        if let loaded, loaded.requests == requests {
            return (loaded.image, loaded.image == nil)
        }
        if let first = requests.first, let image = loader.cachedImage(for: first) {
            return (image, false)
        }
        return (nil, requests.isEmpty)
    }

    /// Whether animations play. Reduce Motion shows their first frame instead: an iOS addition,
    /// since Coil plays them whatever Android's "Remove animations" says.
    private var animates: Bool { !still && !reduceMotion }

    /// The animation to play over the still: the one decoded for these requests, else a memory hit
    /// for the request showing, so it plays on the first frame as a still shows.
    private var currentAnimation: RemoteAnimatedImage? {
        guard animates else { return nil }
        if let animation, animation.requests == requests { return animation.image }
        let showing: RemoteImageRequest?
        if let loaded, loaded.requests == requests {
            showing = loaded.request
        } else {
            showing = requests.first
        }
        return showing.flatMap { loader.cachedAnimation(for: $0) }
    }

    /// Set once the still has loaded from bytes that hold an animation, and the view has a size.
    private var animationTarget: AnimationTarget? {
        guard animates, let loaded, loaded.requests == requests, let request = loaded.request, let image = loaded.image,
              loader.isAnimated(request), boxSize.width > 0, boxSize.height > 0
        else { return nil }
        let longSide = AnimatedImageDecoding.longSide(
            source: CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale),
            box: CGSize(width: boxSize.width * displayScale, height: boxSize.height * displayScale),
            contentMode: contentMode
        )
        return AnimationTarget(requests: requests, request: request, longSide: longSide)
    }

    private func load() async {
        if animation?.requests != requests { animation = nil }
        guard let first = requests.first else {
            loaded = Loaded(requests: requests, request: nil, image: nil)
            return
        }
        if let image = loader.cachedImage(for: first) {
            loaded = Loaded(requests: requests, request: first, image: image)
            onLoaded?()
            return
        }
        if loaded?.requests != requests { loaded = nil }
        let result = await loader.firstLoaded(from: requests, retry: retry)
        guard !Task.isCancelled else { return }
        withAnimation(fadeIn ? HydraMotion.animation(HydraMotion.fade, reduceMotion: reduceMotion) : nil) {
            loaded = Loaded(requests: requests, request: result?.request, image: result?.image)
        }
        if result != nil { onLoaded?() }
    }

    /// Decodes the frames for `target` (or finds them in memory) and plays them over the still,
    /// which stays up if they can't be decoded.
    private func animate(_ target: AnimationTarget?) async {
        guard let target,
              let image = try? await loader.animation(for: target.request, longSide: target.longSide),
              !Task.isCancelled
        else { return }
        animation = LoadedAnimation(requests: target.requests, image: image)
    }

    static func requests(_ url: String?, cacheKey: String?, still: Bool = false, fallbackURLs: [String]) -> [RemoteImageRequest] {
        // The cache key belongs to the first URL only, as on Android; `still` holds for every URL.
        [RemoteImageRequest(url, cacheKey: cacheKey, still: still)].compactMap { $0 }
            + fallbackURLs.compactMap { RemoteImageRequest($0, still: still) }
    }
}

extension RemoteImage where Placeholder == Color, Failure == EmptyView {
    /// `NetworkImage`: `placeholderColor` stays behind the image and shows when it fails.
    public init(
        _ url: String?,
        fallbackURLs: [String] = [],
        cacheKey: String? = nil,
        still: Bool = false,
        accessibilityLabel: String? = nil,
        contentMode: ContentMode = .fill,
        alignment: Alignment = .center,
        placeholderColor: Color = HydraColors.surfaceLow,
        fadeIn: Bool = true,
        loader: RemoteImageLoader = .shared,
        onLoaded: (() -> Void)? = nil
    ) {
        self.init(
            url, fallbackURLs: fallbackURLs, cacheKey: cacheKey, still: still, accessibilityLabel: accessibilityLabel,
            contentMode: contentMode, alignment: alignment, fadeIn: fadeIn, loader: loader, onLoaded: onLoaded
        ) {
            placeholderColor
        } failure: {
            EmptyView()
        }
    }

    /// `RemoteImage` for a `URL`.
    public init(
        url: URL?,
        still: Bool = false,
        accessibilityLabel: String? = nil,
        contentMode: ContentMode = .fill,
        alignment: Alignment = .center,
        placeholderColor: Color = HydraColors.surfaceLow,
        fadeIn: Bool = true,
        loader: RemoteImageLoader = .shared,
        onLoaded: (() -> Void)? = nil
    ) {
        self.init(
            url?.absoluteString, still: still, accessibilityLabel: accessibilityLabel, contentMode: contentMode,
            alignment: alignment, placeholderColor: placeholderColor, fadeIn: fadeIn, loader: loader, onLoaded: onLoaded
        )
    }
}

private struct ImageAccessibility: ViewModifier {
    let label: String?

    func body(content: Content) -> some View {
        if let label {
            content.accessibilityElement().accessibilityLabel(label).accessibilityAddTraits(.isImage)
        } else {
            content.accessibilityHidden(true)
        }
    }
}

#Preview("RemoteImage") {
    VStack(spacing: 16) {
        // No network in previews: the placeholder and failure states.
        RemoteImage(nil as String?)
            .frame(width: 120, height: 180)
            .clipShape(.hydraRounded(HydraRadius.medium))
        RemoteImage(nil as String?) {
            HydraColors.surfaceHigh
        } failure: {
            Image(systemName: "photo").foregroundStyle(HydraColors.secondary)
        }
        .frame(width: 180, height: 100)
        .clipShape(.hydraRounded(HydraRadius.medium))
    }
    .hydraPreviewBackground()
}

#Preview("RemoteImage animated") {
    // A GIF made on the spot: it plays, and holds its first frame with `still` or Reduce Motion.
    HStack(spacing: 16) {
        RemoteImage(PreviewAnimation.gifURL())
            .frame(width: 120, height: 80)
            .clipShape(.hydraRounded(HydraRadius.medium))
        RemoteImage(PreviewAnimation.gifURL(), still: true)
            .frame(width: 120, height: 80)
            .clipShape(.hydraRounded(HydraRadius.medium))
    }
    .hydraPreviewBackground()
}
