import SwiftUI
import HydraDesign
import HydraModel
import HydraData
import HydraShared

// Android's UserUi.kt. Its `LocalSnackbarHostState` is `@Environment(\.toast)` (Navigation.swift);
// `LocalAppCoroutineScope` has no counterpart: work that must outlive a screen runs in an
// unstructured `Task`, which SwiftUI doesn't cancel when the view goes away.

/// Deterministic tile colour shown behind the avatar while it loads.
public func avatarColor(_ user: UserSummary) -> Color {
    Color(hex: AvatarRules.color(userId: user.id))
}

extension UserSummary {
    /// Profile picture, or a pixel bug avatar seeded by the user id when they haven't set one.
    /// `apiURL` is `@Environment(\.hydraAPIURL)`.
    public func avatarImageUrl(apiURL: URL = HydraUIDefaults.productionAPIURL) -> String {
        AvatarRules.imageUrl(userId: id, avatarUrl: avatarUrl, apiURL: apiURL)
    }
}

/// Android's `Presence` → `WithPresence(online:)`: unknown hides the orb, as nil does.
func presenceOrb(_ presence: Presence?) -> Bool? {
    switch presence {
    case nil, .unknown: nil
    case .offline: false
    case .inGame, .online: true
    }
}

/// User avatar with an optional presence orb. `presence` nil hides the orb.
public struct UserAvatar: View {
    private let user: UserSummary
    private let size: CGFloat
    private let presence: Presence?
    private let cornerRadius: CGFloat
    private let ringColor: Color
    private let orbSize: CGFloat
    @Environment(\.hydraAPIURL) private var apiURL

    public init(
        user: UserSummary,
        size: CGFloat = 40,
        presence: Presence? = nil,
        cornerRadius: CGFloat = HydraRadius.extraSmall,
        ringColor: Color = HydraColors.background,
        orbSize: CGFloat = 12
    ) {
        self.user = user
        self.size = size
        self.presence = presence
        self.cornerRadius = cornerRadius
        self.ringColor = ringColor
        self.orbSize = orbSize
    }

    public var body: some View {
        Avatar(
            name: user.displayName,
            background: avatarColor(user),
            size: size,
            imageURL: user.avatarImageUrl(apiURL: apiURL),
            cornerRadius: cornerRadius
        )
        .withPresence(presenceOrb(presence), orbSize: orbSize, ringColor: ringColor)
    }
}

/// What a friend is playing: the game's icon, its title and how long this session has run.
public struct GameActivityLine: View {
    private let currentGame: CurrentGame
    private let iconSize: CGFloat

    public init(currentGame: CurrentGame, iconSize: CGFloat = 18) {
        self.currentGame = currentGame
        self.iconSize = iconSize
    }

    public var body: some View {
        HStack(spacing: 6) {
            RemoteImage(currentGame.iconUrl ?? currentGame.game.coverUrl, alignment: .top)
                .frame(width: iconSize, height: iconSize)
                .clipShape(.rect(cornerRadius: 2))
            Text(currentGame.game.title)
                .font(HydraFont.bodySmall.weight(.medium))
                .foregroundStyle(HydraColors.body)
                .lineLimit(1)
                .layoutPriority(0)
            Text("· \(formatPlaytime(currentGame.sessionMinutes))")
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("User avatars") {
    HStack(spacing: 16) {
        UserAvatar(user: FakeData.ana, presence: .online)
        UserAvatar(user: FakeData.bruno, presence: .offline)
        UserAvatar(user: FakeData.stranger, size: 56)
        UserAvatar(user: FakeData.me, size: 32, presence: .inGame, orbSize: 10)
    }
    .hydraUIPreview()
}

#Preview("Game activity line") {
    VStack(alignment: .leading, spacing: 12) {
        GameActivityLine(currentGame: CurrentGame(game: FakeData.summary(FakeData.hades), sessionMinutes: 42))
        GameActivityLine(currentGame: CurrentGame(game: FakeData.summary(FakeData.witcher), sessionMinutes: 135), iconSize: 16)
    }
    .frame(width: 260, alignment: .leading)
    .hydraUIPreview()
}
