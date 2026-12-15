import SwiftUI
import UIKit

/// An image from a URL, Android's `NetworkImage` (Coil `AsyncImage`) for iOS: memory and disk
/// caches, shared downloads, a placeholder behind the image and a failure view, `contentMode`
/// and `alignment` for the crop, an optional fade-in, fallback URLs, and one retry after a
/// temporary failure. The load starts when the view appears and is cancelled when it disappears.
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Loaded {
        let requests: [RemoteImageRequest]
        let image: UIImage?
    }

    /// - Parameters:
    ///   - url: the image; nil or blank shows `failure`.
    ///   - fallbackURLs: tried in order when `url` fails (a game's cover → its icon).
    ///   - cacheKey: caches `url` under this key instead of the URL itself.
    ///   - accessibilityLabel: what VoiceOver says; nil hides the image from VoiceOver.
    ///   - onLoaded: called once the image shows.
    public init(
        _ url: String?,
        fallbackURLs: [String] = [],
        cacheKey: String? = nil,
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
        requests = RemoteImage.requests(url, cacheKey: cacheKey, fallbackURLs: fallbackURLs)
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
        Color.clear
            .overlay { placeholder }
            .overlay {
                if state.failed { failure.transition(.opacity) }
            }
            .overlay(alignment: alignment) {
                if let image = state.image {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .transition(.opacity)
                }
            }
            .clipped()
            .task(id: requests) { await load() }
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

    private func load() async {
        guard let first = requests.first else {
            loaded = Loaded(requests: requests, image: nil)
            return
        }
        if let image = loader.cachedImage(for: first) {
            loaded = Loaded(requests: requests, image: image)
            onLoaded?()
            return
        }
        if loaded?.requests != requests { loaded = nil }
        let image = await loader.firstImage(from: requests, retry: retry)
        guard !Task.isCancelled else { return }
        withAnimation(fadeIn ? HydraMotion.animation(HydraMotion.fade, reduceMotion: reduceMotion) : nil) {
            loaded = Loaded(requests: requests, image: image)
        }
        if image != nil { onLoaded?() }
    }

    static func requests(_ url: String?, cacheKey: String?, fallbackURLs: [String]) -> [RemoteImageRequest] {
        // The cache key belongs to the first URL only, as on Android.
        [RemoteImageRequest(url, cacheKey: cacheKey)].compactMap { $0 } + fallbackURLs.compactMap { RemoteImageRequest($0) }
    }
}

extension RemoteImage where Placeholder == Color, Failure == EmptyView {
    /// `NetworkImage`: `placeholderColor` stays behind the image and shows when it fails.
    public init(
        _ url: String?,
        fallbackURLs: [String] = [],
        cacheKey: String? = nil,
        accessibilityLabel: String? = nil,
        contentMode: ContentMode = .fill,
        alignment: Alignment = .center,
        placeholderColor: Color = HydraColors.surfaceLow,
        fadeIn: Bool = true,
        loader: RemoteImageLoader = .shared,
        onLoaded: (() -> Void)? = nil
    ) {
        self.init(
            url, fallbackURLs: fallbackURLs, cacheKey: cacheKey, accessibilityLabel: accessibilityLabel,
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
        accessibilityLabel: String? = nil,
        contentMode: ContentMode = .fill,
        alignment: Alignment = .center,
        placeholderColor: Color = HydraColors.surfaceLow,
        fadeIn: Bool = true,
        loader: RemoteImageLoader = .shared,
        onLoaded: (() -> Void)? = nil
    ) {
        self.init(
            url?.absoluteString, accessibilityLabel: accessibilityLabel, contentMode: contentMode,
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
