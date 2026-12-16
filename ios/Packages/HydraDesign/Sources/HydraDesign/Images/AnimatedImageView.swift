import SwiftUI
import UIKit

/// Plays a `RemoteAnimatedImage`, since SwiftUI's `Image` draws one frame. `RemoteImage` lays it
/// out exactly as it lays out a still (its own aspect ratio, then the content mode), so this only
/// stretches the frames over the bounds it's given.
struct AnimatedImageView: UIViewRepresentable {
    let animation: RemoteAnimatedImage

    func makeUIView(context: Context) -> AnimatedFrameView {
        AnimatedFrameView()
    }

    func updateUIView(_ view: AnimatedFrameView, context: Context) {
        view.play(animation)
    }

    /// Takes the size offered, like a resizable `Image`; its natural size is the picture's.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: AnimatedFrameView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: animation.sourcePixelSize)
    }
}

/// A `UIImageView` showing the first frame, with the frames played by a discrete keyframe
/// animation of its layer's contents. Each frame stays up for its own delay (`animationImages`
/// would give every frame the same time), and Core Animation flips them without waking the app.
final class AnimatedFrameView: UIImageView {
    static let animationKey = "hydra.frames"

    private(set) var animation: RemoteAnimatedImage?

    init() {
        super.init(frame: .zero)
        contentMode = .scaleToFill
        isUserInteractionEnabled = false
        isAccessibilityElement = false
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func play(_ animation: RemoteAnimatedImage) {
        guard animation !== self.animation else { return }
        self.animation = animation
        image = animation.frames.first.map { UIImage(cgImage: $0) }
        restart()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }

    /// Plays from the first frame while in a window; out of one, nothing runs.
    private func restart() {
        layer.removeAnimation(forKey: Self.animationKey)
        guard window != nil, let animation, let keyframes = Self.keyframes(for: animation) else { return }
        layer.add(keyframes, forKey: Self.animationKey)
    }

    /// The frames as one looping, discrete animation: frame `i` shows from the sum of the delays
    /// before it, for its own delay.
    static func keyframes(for animation: RemoteAnimatedImage) -> CAKeyframeAnimation? {
        let duration = animation.duration
        guard animation.frames.count > 1, animation.delays.count == animation.frames.count, duration > 0 else { return nil }
        var elapsed = 0.0
        var keyTimes: [NSNumber] = [0]
        for delay in animation.delays.dropLast() {
            elapsed += delay
            keyTimes.append(NSNumber(value: elapsed / duration))
        }
        // Discrete mode wants one more key time than values, ending at 1.
        keyTimes.append(1)
        let keyframes = CAKeyframeAnimation(keyPath: "contents")
        keyframes.values = animation.frames
        keyframes.keyTimes = keyTimes
        keyframes.calculationMode = .discrete
        keyframes.duration = duration
        // Loops forever, as Coil's default repeat count does.
        keyframes.repeatCount = .infinity
        // Kept when the app goes to the background, which would otherwise remove it.
        keyframes.isRemovedOnCompletion = false
        return keyframes
    }
}

/// Plays a `RemoteAnimatedImage` for views that lay out their own images (the recompilation
/// README). Stretches over the frame it's given, like a resizable `Image`: give it the same
/// `aspectRatio` and `frame` you'd give the still.
public struct AnimatedImage: View {
    private let animation: RemoteAnimatedImage

    public init(_ animation: RemoteAnimatedImage) {
        self.animation = animation
    }

    public var body: some View {
        AnimatedImageView(animation: animation)
    }
}
