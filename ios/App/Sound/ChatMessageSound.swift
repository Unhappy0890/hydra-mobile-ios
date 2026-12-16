import AVFoundation
import os

/// The short sound for a friend's message arriving. Android's `ChatMessageSound`: one preloaded
/// sound, played at 0.35, mixed with whatever else plays and silenced by the ring/silent switch.
@MainActor
final class ChatMessageSound {
    private static let volume: Float = 0.35
    private static let logger = Logger(subsystem: "gg.hydralauncher.mobile", category: "ChatSound")

    private let player: AVAudioPlayer?

    init(bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: "chat_message", withExtension: "wav") else {
            Self.logger.error("chat_message.wav is missing from the bundle")
            player = nil
            return
        }
        do {
            // Ambient: a sound effect, not playback. It respects the silent switch and never
            // interrupts the user's music (Android's USAGE_NOTIFICATION_COMMUNICATION_INSTANT).
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = Self.volume
            player.prepareToPlay()
            self.player = player
        } catch {
            Self.logger.error("Couldn't load the chat sound: \(error.localizedDescription)")
            player = nil
        }
    }

    /// One stream, as Android's `setMaxStreams(1)`: a new message restarts the sound.
    func play() {
        guard let player else { return }
        player.currentTime = 0
        player.play()
    }
}
