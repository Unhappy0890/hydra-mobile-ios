import SwiftUI
import UIKit
import HydraDesign
import HydraModel
import HydraUI

// Port of Android's `chat/ChatBubbles.kt`: a message with its images, reactions, quote and status.

/// A ring around a message: it's the one a sheet or the reply is about, or the one just jumped to.
enum Highlight: Sendable { case none, active, flash }

/// What a message's long press offers; nil hides it (the Hydra chat, removed messages, ones not delivered).
struct MessageActions {
    var canSend: Bool
    var onReact: @MainActor (String) -> Void
    var onMoreReactions: @MainActor () -> Void
    var onReply: @MainActor () -> Void
    var onCopy: @MainActor () -> Void
    var onReport: @MainActor () -> Void
}

/// One message with its images, reactions and, at the end of a group, its time. Long press opens
/// the actions; swiping it toward the middle replies.
struct MessageRow: View {
    let row: ChatMessageRow
    let friendName: String
    let maxBubbleWidth: CGFloat
    let highlight: Highlight
    let canSend: Bool
    let revealedImages: Set<String>
    let actions: MessageActions?
    var onSwipeReply: @MainActor () -> Void = {}
    var onQuoteClick: @MainActor () -> Void = {}
    var onLinkClick: @MainActor (String) -> Void = { _ in }
    var onReactionClick: @MainActor (String) -> Void = { _ in }
    var onRevealImage: @MainActor (String) -> Void = { _ in }
    var onOpenImage: @MainActor (ChatImage) -> Void = { _ in }
    var onRetry: @MainActor () -> Void = {}
    var onRemove: @MainActor () -> Void = {}

    private var message: ChatMessage { row.message }
    private var delivered: Bool { message.status == .sent && message.seq != nil }

    var body: some View {
        let mine = message.fromMe
        let emojiOnly = row.emojiCount > 0
        // Replies keep their bubble to hold the quote, and captions sit under their images.
        let hasBubble = !message.text.isEmpty || message.isReply || (message.hidden && !message.hasImages)
        let longPress = delivered && !message.hidden ? actions : nil
        let bubbled = hasBubble && !(message.hidden && message.hasImages)
        VStack(alignment: mine ? .trailing : .leading, spacing: 0) {
            VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
                if message.hasImages {
                    MessageImages(
                        message: message,
                        friendName: friendName,
                        highlight: highlight,
                        revealed: revealedImages,
                        actions: longPress,
                        onReveal: onRevealImage,
                        onOpen: onOpenImage,
                        onRetry: onRetry
                    )
                }
                if bubbled {
                    Bubble(
                        message: message,
                        friendName: friendName,
                        first: row.first || message.hasImages,
                        last: row.last,
                        emojiCount: row.emojiCount,
                        maxWidth: maxBubbleWidth,
                        highlight: message.hasImages ? .none : highlight,
                        actions: longPress,
                        onQuoteClick: onQuoteClick,
                        onLinkClick: onLinkClick
                    )
                }
            }
            .modifier(SwipeToReply(enabled: delivered && canSend && !message.hidden, towardsStart: mine, onReply: onSwipeReply))
            if !message.reactions.isEmpty && !message.hidden {
                ReactionPills(
                    reactions: message.reactions,
                    friendName: friendName,
                    canSend: canSend && delivered,
                    onClick: onReactionClick
                )
                .padding(.horizontal, 8)
                // Pulled up over the bubble's edge, unless the emoji stand alone.
                .padding(.top, emojiOnly ? 2 : -8)
                .zIndex(1)
            }
            if message.hasImages && message.status != .sent {
                ImagesStatusLine(message: message, onRetry: onRetry, onRemove: onRemove)
            } else if message.status == .failed {
                NotSentLine(onRetry: onRetry)
            } else if row.last {
                Text(formatTime(message.createdAt))
                    .font(.caption)
                    .foregroundStyle(ChatColors.metaText)
                    .padding(.top, 4)
                    .padding(.horizontal, 4)
                    // The bubble already says when it was sent.
                    .accessibilityHidden(bubbled)
            }
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .padding(.top, row.first ? 12 : 2)
    }
}

private struct Bubble: View {
    let message: ChatMessage
    let friendName: String
    let first: Bool
    let last: Bool
    let emojiCount: Int
    let maxWidth: CGFloat
    let highlight: Highlight
    let actions: MessageActions?
    let onQuoteClick: @MainActor () -> Void
    let onLinkClick: @MainActor (String) -> Void

    @ScaledMetric(relativeTo: .body) private var bigEmoji: CGFloat = 40
    @ScaledMetric(relativeTo: .body) private var mediumEmoji: CGFloat = 28

    private static var removed: String { String(localized: "Message removed for breaking chat rules", bundle: #bundle) }

    var body: some View {
        let mine = message.fromMe
        let emojiOnly = emojiCount > 0
        let shape = BubbleShape(mine: mine, first: first, last: last)
        let failed = message.status == .failed && !message.hasImages
        VStack(alignment: .leading, spacing: 0) {
            if message.hidden {
                HStack(spacing: 6) {
                    HydraIconImage(.ban)
                        .font(.footnote)
                        .foregroundStyle(mine ? HydraColors.background : HydraColors.secondary)
                    Text(Self.removed)
                        .font(HydraFont.body.italic())
                        .foregroundStyle(mine ? HydraColors.background.opacity(0.75) : HydraColors.secondary)
                }
            } else {
                if message.isReply { Quote(message: message, friendName: friendName, onClick: onQuoteClick) }
                if !message.text.isEmpty {
                    LinkedText(text: message.text, mine: mine, onLinkClick: onLinkClick)
                        .font(emojiOnly ? .system(size: emojiCount <= 3 ? bigEmoji : mediumEmoji) : HydraFont.body)
                        .foregroundStyle(mine && !emojiOnly ? HydraColors.background : HydraColors.muted)
                }
            }
        }
        .padding(.horizontal, emojiOnly ? 2 : 14)
        .padding(.vertical, emojiOnly ? 0 : 9)
        .background {
            if !emojiOnly {
                shape.fill(mine ? HydraColors.muted : HydraColors.surfaceLow)
                if failed {
                    shape.stroke(HydraColors.error, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                } else if !mine {
                    shape.strokeBorder(HydraColors.border, lineWidth: 1)
                }
            }
        }
        .contentShape(.contextMenuPreview, shape)
        .ring(highlight, radius: BubbleShape.large)
        .opacity(message.status == .sent ? 1 : 0.6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(messageAccessibilityLabel(message, friendName: friendName))
        .modifier(MessageActionsMenu(message: message, actions: actions))
        .frame(maxWidth: maxWidth, alignment: mine ? .trailing : .leading)
    }
}

/// What VoiceOver reads for a bubble: who sent it, what it says (Android's `chat_message_cd_mine` /
/// `chat_message_cd_friend`), then when.
func messageAccessibilityLabel(_ message: ChatMessage, friendName: String) -> String {
    let text = message.hidden ? String(localized: "Message removed for breaking chat rules", bundle: #bundle) : message.text
    let said = message.fromMe ? String(localized: "You: \(text)", bundle: #bundle) : String(localized: "\(friendName): \(text)", bundle: #bundle)
    return "\(said), \(formatTime(message.createdAt))"
}

/// The message's text with its http(s) links tappable, in the bubble's link colour.
private struct LinkedText: View {
    let text: String
    let mine: Bool
    let onLinkClick: @MainActor (String) -> Void

    var body: some View {
        let (attributed, links) = Self.attributed(text)
        Text(attributed)
            .tint(mine ? HydraColors.chatLinkOnMine : HydraColors.chatLinkOnFriend)
            .environment(\.openURL, OpenURLAction { url in
                onLinkClick(links[url.absoluteString] ?? url.absoluteString)
                return .handled
            })
    }

    /// The text as runs, links marked and underlined, and each link's URL back to the text it came from.
    static func attributed(_ text: String) -> (AttributedString, [String: String]) {
        var result = AttributedString()
        var links: [String: String] = [:]
        for part in textParts(text) {
            var run = AttributedString(part.text)
            if let link = part.url, let url = chatLinkURL(link) {
                run.link = url
                run.underlineStyle = .single
                links[url.absoluteString] = link
            }
            result += run
        }
        return (result, links)
    }
}

/// A link from a message as a URL, percent-encoding what `URL` won't take as typed.
func chatLinkURL(_ link: String) -> URL? {
    URL(string: link) ?? link.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init(string:))
}

private struct Quote: View {
    let message: ChatMessage
    let friendName: String
    let onClick: @MainActor () -> Void

    var body: some View {
        let mine = message.fromMe
        let container = mine ? HydraColors.background.opacity(0.08) : HydraColors.divider
        let quoteText = mine ? HydraColors.background.opacity(0.66) : HydraColors.body.opacity(0.75)
        let strong = mine ? HydraColors.background : HydraColors.muted
        Group {
            if let reply = message.reply {
                Button(action: onClick) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            HydraIconImage(.reply).font(.caption2.weight(.semibold))
                            Text(reply.fromMe ? String(localized: "You", bundle: #bundle) : friendName)
                                .font(.caption.weight(.bold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(strong)
                        Text(quotedText(reply))
                            .font(reply.hidden ? .caption.italic() : .caption)
                            .foregroundStyle(quoteText)
                            .lineLimit(1)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "Go to the original message", bundle: #bundle))
            } else {
                Text("The original message is no longer available", bundle: #bundle)
                    .font(.caption.italic())
                    .foregroundStyle(quoteText)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(container, in: .rect(cornerRadius: 8, style: .continuous))
        .padding(.bottom, 6)
    }
}

/// What a quote of `reply` says: its text, that it was removed, or how many images it had.
func quotedText(_ reply: ChatReply) -> String {
    if reply.hidden { return String(localized: "Message removed for breaking chat rules", bundle: #bundle) }
    if !reply.text.isEmpty { return reply.text }
    if reply.imageCount > 0 { return chatImagesLabel(reply.imageCount) }
    return ""
}

/// Yours and your friend's reactions: one pill each, or one with a 2 when they match.
private struct ReactionPills: View {
    let reactions: [ChatReaction]
    let friendName: String
    let canSend: Bool
    let onClick: @MainActor (String) -> Void

    var body: some View {
        let mine = reactions.first { $0.fromMe }
        let theirs = reactions.first { !$0.fromMe }
        let pills: [Pill] = if let mine, let theirs, mine.emoji == theirs.emoji {
            [Pill(emoji: mine.emoji, mine: true, friend: true, pending: mine.pending)]
        } else {
            [
                theirs.map { Pill(emoji: $0.emoji, mine: false, friend: true, pending: false) },
                mine.map { Pill(emoji: $0.emoji, mine: true, friend: false, pending: $0.pending) },
            ].compactMap { $0 }
        }
        HStack(spacing: 4) {
            ForEach(pills, id: \.self) { pill in
                ReactionPill(pill: pill, friendName: friendName, myEmoji: mine?.emoji, canSend: canSend) { onClick(pill.emoji) }
            }
        }
    }
}

private struct Pill: Hashable {
    let emoji: String
    let mine: Bool
    let friend: Bool
    let pending: Bool
}

private struct ReactionPill: View {
    let pill: Pill
    let friendName: String
    let myEmoji: String?
    let canSend: Bool
    let onClick: @MainActor () -> Void

    @State private var explaining = false
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 28

    private var label: String {
        if pill.mine && pill.friend { return String(localized: "You and \(friendName) reacted with \(pill.emoji)", bundle: #bundle) }
        if pill.mine { return String(localized: "You reacted with \(pill.emoji)", bundle: #bundle) }
        return String(localized: "\(friendName) reacted with \(pill.emoji)", bundle: #bundle)
    }

    private var hint: String? {
        if !canSend { return nil }
        if pill.mine && pill.friend { return String(localized: "Tap to remove yours", bundle: #bundle) }
        if pill.mine { return String(localized: "Tap to remove", bundle: #bundle) }
        if myEmoji != nil { return String(localized: "Tap to switch to \(pill.emoji)", bundle: #bundle) }
        return String(localized: "Tap to react too", bundle: #bundle)
    }

    var body: some View {
        let shape = Capsule()
        HStack(spacing: 4) {
            Text(pill.emoji).font(HydraFont.body)
            if pill.mine && pill.friend {
                Text(verbatim: "2").font(.caption.weight(.bold)).foregroundStyle(HydraColors.muted)
            }
        }
        .padding(.horizontal, 9)
        .frame(minHeight: height)
        .background(pill.mine ? HydraColors.surfaceHighest : HydraColors.surfaceLow, in: shape)
        .overlay(shape.strokeBorder(pill.mine ? HydraColors.muted.opacity(0.6) : HydraColors.borderStrong, lineWidth: 1))
        // The page-coloured ring cuts the pill out of the bubble edge it overlaps.
        .padding(2)
        .background(HydraColors.background, in: shape)
        .opacity(pill.pending ? 0.6 : 1)
        .contentShape(shape)
        .onTapGesture { if canSend { onClick() } else { explaining = true } }
        .onLongPressGesture { explaining = true }
        .popover(isPresented: $explaining, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(HydraFont.bodySmall.weight(.semibold)).foregroundStyle(HydraColors.muted)
                if let hint { Text(hint).font(.caption).foregroundStyle(HydraColors.secondary) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .presentationCompactAdaptation(.popover)
            .task {
                try? await Task.sleep(for: .milliseconds(2_500))
                explaining = false
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityHint(hint ?? "")
        .accessibilityAddTraits(canSend ? .isButton : [])
        .accessibilityAction { if canSend { onClick() } }
    }
}

/// "Not sent · Retry" under a text message that failed.
private struct NotSentLine: View {
    let onRetry: @MainActor () -> Void

    var body: some View {
        HStack(spacing: 6) {
            HydraIconImage(.alertCircle).font(.footnote)
            Text(String(localized: "Not sent", bundle: #bundle) + " ·").font(.caption)
            Button(action: onRetry) {
                Text("Retry", bundle: #bundle).font(.caption.weight(.bold)).underline()
            }
            .buttonStyle(HydraTextButtonStyle())
        }
        .foregroundStyle(HydraColors.errorText)
        .padding(.top, 2)
    }
}

/// Drag a message toward the middle past 64 pt to reply; it springs back either way. Only a
/// mostly sideways drag that starts toward the middle takes it, so the list still scrolls.
private struct SwipeToReply: ViewModifier {
    let enabled: Bool
    let towardsStart: Bool
    let onReply: @MainActor () -> Void

    @State private var offset: CGFloat = 0
    @State private var armed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let threshold: CGFloat = 64
    private static let limit: CGFloat = 96

    func body(content: Content) -> some View {
        let direction: CGFloat = towardsStart ? -1 : 1
        content
            .offset(x: offset)
            .background(alignment: towardsStart ? .trailing : .leading) {
                if offset != 0 {
                    HydraIconImage(.reply)
                        .font(.body)
                        .foregroundStyle(HydraColors.secondary)
                        .opacity(min(abs(offset) / Self.threshold, 1))
                        .accessibilityHidden(true)
                }
            }
            .gesture(
                HorizontalSwipe(enabled: enabled, towardsStart: towardsStart) { translation in
                    let clamped = min(max(translation * direction, 0), Self.limit) * direction
                    offset = clamped
                    let wasArmed = armed
                    armed = abs(clamped) >= Self.threshold
                    if armed && !wasArmed { HydraHaptics.threshold() }
                } onEnd: { cancelled in
                    if armed && !cancelled { onReply() }
                    armed = false
                    withAnimation(HydraMotion.animation(.spring(response: 0.3, dampingFraction: 0.8), reduceMotion: reduceMotion)) { offset = 0 }
                }
            )
    }
}

/// A pan that only begins sideways, toward the middle: the list's own vertical pan keeps scrolling.
private struct HorizontalSwipe: UIGestureRecognizerRepresentable {
    let enabled: Bool
    let towardsStart: Bool
    let onChange: @MainActor (CGFloat) -> Void
    let onEnd: @MainActor (_ cancelled: Bool) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        updateUIGestureRecognizer(pan, context: context)
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.enabled = enabled
        context.coordinator.towardsStart = towardsStart
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .changed: onChange(recognizer.translation(in: recognizer.view).x)
        case .ended: onEnd(false)
        case .cancelled, .failed: onEnd(true)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var enabled = false
        var towardsStart = false

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            // A drag from the leading edge's strip is back, as on Android, even over a bubble's
            // hit area (it reaches left of the bubble) and however fast it runs.
            guard enabled, let pan = recognizer as? UIPanGestureRecognizer, !pan.startedInBackSwipeZone else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.5 && (towardsStart ? velocity.x < 0 : velocity.x > 0)
        }

        /// The same order as the profile's tab swipe (`BackSwipeOrder`): the full-width back swipe
        /// waits for this one and takes the drags it declines (the edge strip's); the edge back
        /// swipe goes first.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            BackSwipeOrder.contentBackSwipeWaits(for: recognizer, other: other)
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldRequireFailureOf other: UIGestureRecognizer) -> Bool {
            BackSwipeOrder.waitsForEdgeBackSwipe(recognizer, other: other)
        }
    }
}

/// Friend bubbles round the sender's (leading) corners fully only at a group's ends; yours mirror that.
struct BubbleShape: InsettableShape {
    static let large: CGFloat = 18
    static let small: CGFloat = 6

    let mine: Bool
    let first: Bool
    let last: Bool
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let top = first ? Self.large : Self.small
        let bottom = last ? Self.large : Self.small
        let radii = mine
            ? RectangleCornerRadii(topLeading: Self.large, bottomLeading: Self.large, bottomTrailing: bottom, topTrailing: top)
            : RectangleCornerRadii(topLeading: top, bottomLeading: bottom, bottomTrailing: Self.large, topTrailing: Self.large)
        return UnevenRoundedRectangle(cornerRadii: radii, style: .continuous).inset(by: inset).path(in: rect)
    }

    func inset(by amount: CGFloat) -> BubbleShape {
        var shape = self
        shape.inset += amount
        return shape
    }
}

extension View {
    /// The highlight ring, 3 pt outside the view.
    func ring(_ highlight: Highlight, radius: CGFloat) -> some View {
        overlay {
            if highlight != .none {
                RoundedRectangle(cornerRadius: radius + 3, style: .continuous)
                    .stroke(HydraColors.muted.opacity(highlight == .flash ? 0.9 : 0.5), lineWidth: highlight == .flash ? 2 : 1)
                    .padding(-3)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// The time a message was sent, in the device's 12- or 24-hour style.
func formatTime(_ millis: Int64) -> String {
    Date(epochMillis: millis).formatted(date: .omitted, time: .shortened)
}

/// The chat's colours that aren't design tokens.
enum ChatColors {
    /// Kotlin's `MetaText`: times and status lines.
    static let metaText = HydraColors.body.opacity(0.6)
}
