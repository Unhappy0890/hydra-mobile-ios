import SwiftUI
import AVKit
import Observation

/// Plays a trailer stream (Steam serves HLS, older titles MP4). Inline it's muted, looping and
/// chromeless, for the media carousel; otherwise it's the system player with its controls. The
/// player lives as long as this view and pauses while the app is in the background.
struct TrailerPlayer: View {
    let url: String
    var autoplay = true
    var inline = false
    var onFirstFrame: @MainActor () -> Void = {}
    var onError: @MainActor () -> Void = {}

    @State private var controller = TrailerController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // One container, so the lifecycle modifiers below belong to it and not to whichever
        // child is showing.
        ZStack {
            Color.clear
            if let player = controller.player {
                if inline {
                    PlayerLayerView(player: player, onReadyForDisplay: onFirstFrame)
                } else {
                    SystemPlayerView(player: player)
                }
            }
        }
        .accessibilityLabel("Play trailer")
        .task(id: url) {
            controller.load(url: url, inline: inline, autoplay: autoplay, onError: onError)
        }
        .onDisappear { controller.release() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: controller.player?.pause()
            case .active: if inline && autoplay { controller.player?.play() }
            default: break
            }
        }
    }
}

@MainActor @Observable
private final class TrailerController {
    private(set) var player: AVPlayer?
    @ObservationIgnored private var looper: AVPlayerLooper?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    func load(url: String, inline: Bool, autoplay: Bool, onError: @escaping @MainActor () -> Void) {
        release()
        guard let streamURL = URL(string: url) else {
            onError()
            return
        }
        let item = AVPlayerItem(url: streamURL)
        let player: AVPlayer
        if inline {
            let queue = AVQueuePlayer()
            queue.isMuted = true
            let looper = AVPlayerLooper(player: queue, templateItem: item)
            observations.append(looper.observe(\.status, options: [.new]) { looper, _ in
                guard looper.status == .failed else { return }
                Task { @MainActor in onError() }
            })
            self.looper = looper
            player = queue
        } else {
            player = AVPlayer(playerItem: item)
            observations.append(item.observe(\.status, options: [.new]) { item, _ in
                guard item.status == .failed else { return }
                Task { @MainActor in onError() }
            })
        }
        player.preventsDisplaySleepDuringVideoPlayback = !inline
        self.player = player
        if autoplay { player.play() }
    }

    func release() {
        observations.forEach { $0.invalidate() }
        observations = []
        player?.pause()
        looper?.disableLooping()
        looper = nil
        player = nil
    }
}

/// The system player, with its own controls (Android's stock Media3 controller).
private struct SystemPlayerView: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.videoGravity = .resizeAspect
        controller.view.backgroundColor = .black
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }

    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: ()) {
        controller.player = nil
    }
}

/// An `AVPlayerLayer` with no controls or background, reporting its first rendered frame.
private struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    let onReadyForDisplay: @MainActor () -> Void

    func makeUIView(context: Context) -> PlayerLayerUIView {
        let view = PlayerLayerUIView()
        view.backgroundColor = .clear
        view.playerLayer.videoGravity = .resizeAspect
        view.attach(player, onReadyForDisplay: onReadyForDisplay)
        return view
    }

    func updateUIView(_ view: PlayerLayerUIView, context: Context) {
        if view.playerLayer.player !== player { view.attach(player, onReadyForDisplay: onReadyForDisplay) }
    }

    static func dismantleUIView(_ view: PlayerLayerUIView, coordinator: ()) {
        view.detach()
    }
}

private final class PlayerLayerUIView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    private var readiness: NSKeyValueObservation?

    func attach(_ player: AVPlayer, onReadyForDisplay: @escaping @MainActor () -> Void) {
        playerLayer.player = player
        readiness = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
            guard layer.isReadyForDisplay else { return }
            Task { @MainActor in onReadyForDisplay() }
        }
    }

    func detach() {
        readiness?.invalidate()
        readiness = nil
        playerLayer.player = nil
    }
}
