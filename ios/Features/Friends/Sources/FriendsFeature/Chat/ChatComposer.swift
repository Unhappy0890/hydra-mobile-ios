import SwiftUI
import PhotosUI
import HydraDesign
import HydraModel
import HydraUI

// The composer from Android's `ConversationScreen.kt` (`Composer`, `ReplyStrip`, `SendButton`,
// `KeyboardArea`), laid out as the design canvas's glass composer: the image button beside a glass
// field, the emoji toggle and send button inside it, the reply strip floating above.

/// What the line under the composer says, in Kotlin's order of priority.
struct ComposerHint: Equatable, Sendable {
    enum Kind: Sendable { case plain, typing, offline }

    let text: String
    let error: Bool
    var kind: Kind = .plain
}

func composerHint(
    friendName: String,
    canSend: Bool,
    coolingDown: Bool,
    imageError: ChatImageError?,
    reactionHint: ReactionHint?,
    tooLongBy: Int,
    typing: Bool,
    offline: Bool
) -> ComposerHint? {
    if !canSend { return ComposerHint(text: "You can only message friends. Your history with \(friendName) stays here.", error: false) }
    if coolingDown { return ComposerHint(text: "You're sending messages too fast. Wait a moment before sending more.", error: true) }
    if let imageError { return ComposerHint(text: imageErrorText(imageError), error: true) }
    switch reactionHint {
    case .rateLimited: return ComposerHint(text: "You're reacting too fast. Wait a moment and try again.", error: true)
    case .failed: return ComposerHint(text: "Couldn't save your reaction. Try again.", error: true)
    case nil: break
    }
    if tooLongBy > 0 {
        let unit = tooLongBy == 1 ? "character" : "characters"
        return ComposerHint(text: "Too long to send. Remove \(tooLongBy) \(unit).", error: true)
    }
    if typing { return ComposerHint(text: "\(friendName) is typing…", error: false, kind: .typing) }
    if offline { return ComposerHint(text: "\(friendName) is offline. They'll see your messages when they're back.", error: false, kind: .offline) }
    return nil
}

/// The draft's length as the API counts it: trimmed, in UTF-16 units (Kotlin's `String.length`).
func draftLength(_ draft: String) -> Int {
    draft.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count
}

/// Whether the send button sends: text within the limit, or images with no more text than that.
func isSendable(length: Int, hasImages: Bool, coolingDown: Bool, preparingImages: Bool) -> Bool {
    ((1...messageMaxLength).contains(length) || (hasImages && length <= messageMaxLength)) && !coolingDown && !preparingImages
}

/// "1,850 / 2,000" once the draft nears the limit.
func composerCounter(length: Int) -> String? {
    length >= messageCounterFrom ? "\(length.formatted()) / \(messageMaxLength.formatted())" : nil
}

/// Cooldowns last up to the API's 10-second window; the ring drains over that.
private let cooldownSpan: Double = 10_000

struct Composer: View {
    @Bindable var model: ConversationViewModel
    let canSend: Bool
    let typing: Bool
    let offline: Bool
    let replyTo: ChatMessage?
    @Binding var emojiPanelOpen: Bool
    /// The keyboard's height above the bottom safe area, once it has shown.
    let keyboardHeight: CGFloat?
    let onShowReply: @MainActor () -> Void

    @FocusState private var focused: Bool
    @State private var picked: [PhotosPickerItem] = []
    @State private var pickingImages = false
    @State private var now = currentEpochMillis()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var controlSize: CGFloat = 36
    @ScaledMetric(relativeTo: .body) private var barHeight: CGFloat = 48

    private var friendName: String { model.friend.displayName }

    var body: some View {
        let draft = model.draft
        let images = model.draftImages
        let length = draftLength(draft)
        let tooLongBy = length - messageMaxLength
        let coolingDown = now < model.cooldownUntil
        let cooldownSeconds = coolingDown ? Int((Double(model.cooldownUntil - now) / 1_000).rounded(.up)) : 0
        let hint = composerHint(
            friendName: friendName, canSend: canSend, coolingDown: coolingDown, imageError: model.imageError,
            reactionHint: model.reactionHint, tooLongBy: tooLongBy, typing: typing, offline: offline
        )
        let counter = composerCounter(length: length)
        let attachWidth = model.imagesEnabled ? barHeight + 8 : 0
        VStack(spacing: 0) {
            bar(
                draft: draft, images: images, length: length, tooLongBy: tooLongBy, coolingDown: coolingDown,
                cooldownSeconds: cooldownSeconds, hint: hint, counter: counter, attachWidth: attachWidth
            )
            if emojiPanelOpen {
                // The panel takes the keyboard's place under the composer.
                EmojiPanel(recent: model.recentEmoji, onPick: model.insertEmoji)
                    .frame(height: keyboardHeight ?? 300)
                    .transition(.move(edge: .bottom))
            }
        }
        .animation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion), value: replyTo?.id)
        .animation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion), value: hint)
        .task(id: model.cooldownUntil) {
            // Kotlin's 100 ms ticker while the cooldown runs.
            while currentEpochMillis() < model.cooldownUntil {
                now = currentEpochMillis()
                guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return }
            }
            now = currentEpochMillis()
        }
        .onChange(of: model.replyToSeq) { _, seq in
            if seq != nil { focusField() }
        }
        .onChange(of: focused) { _, isFocused in
            if isFocused && emojiPanelOpen { emojiPanelOpen = false }
        }
        .onChange(of: canSend) { _, can in
            if !can { emojiPanelOpen = false }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            model.addImages { await loadPickedImages(items) }
        }
    }

    private func bar(
        draft: String,
        images: [ChatDraftImage],
        length: Int,
        tooLongBy: Int,
        coolingDown: Bool,
        cooldownSeconds: Int,
        hint: ComposerHint?,
        counter: String?,
        attachWidth: CGFloat
    ) -> some View {
        VStack(spacing: 0) {
            GlassEffectContainer(spacing: 8) {
                VStack(spacing: 8) {
                    if let replyTo {
                        ReplyStrip(replyTo: replyTo, friendName: friendName, onShow: onShowReply, onCancel: model.cancelReply)
                            .padding(.leading, attachWidth)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    HStack(alignment: .bottom, spacing: 8) {
                        if model.imagesEnabled { imageButton(images: images) }
                        field(draft: draft, images: images, overLimit: tooLongBy > 0, cooldownSeconds: cooldownSeconds, sendable: isSendable(
                            length: length, hasImages: !images.isEmpty, coolingDown: coolingDown, preparingImages: model.preparingImages
                        ), cooldownProgress: coolingDown ? min(max(Double(model.cooldownUntil - now) / cooldownSpan, 0), 1) : 0)
                    }
                }
            }
            if hint != nil || counter != nil {
                HintLine(hint: hint, counter: counter, counterError: tooLongBy > 0)
                    .padding(.leading, attachWidth + 12)
                    .padding(.trailing, 4)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private func focusField() {
        emojiPanelOpen = false
        focused = true
    }

    private func imageButton(images: [ChatDraftImage]) -> some View {
        Button { pickingImages = true } label: {
            ZStack {
                if model.preparingImages {
                    ProgressView().tint(HydraColors.secondary)
                } else {
                    HydraIconImage(.plus).font(.title3.weight(.medium))
                }
            }
            .frame(width: barHeight, height: barHeight)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(canSend && images.count < imagesPerMessage ? HydraColors.muted : HydraColors.disabled)
        .disabled(!canSend || model.preparingImages || images.count >= imagesPerMessage)
        .glassEffect(.regular.interactive(), in: Circle())
        .accessibilityLabel("Add images")
        .photosPicker(isPresented: $pickingImages, selection: $picked, maxSelectionCount: imagesPerMessage, selectionBehavior: .ordered, matching: .images)
    }

    private func field(
        draft: String,
        images: [ChatDraftImage],
        overLimit: Bool,
        cooldownSeconds: Int,
        sendable: Bool,
        cooldownProgress: Double
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: barHeight / 2, style: .continuous)
        let placeholder = "Message \(friendName)"
        let showSend = !draft.isEmpty || !images.isEmpty || cooldownSeconds > 0
        return VStack(alignment: .leading, spacing: 0) {
            if !images.isEmpty {
                ComposerImages(images: images, onToggleSpoiler: model.toggleSpoiler, onRemove: model.removeImage)
                    .padding(.horizontal, 4)
            }
            HStack(alignment: .bottom, spacing: 2) {
                TextField(
                    placeholder,
                    text: Binding(get: { model.draft }, set: { model.onDraftChange($0) }),
                    prompt: Text(placeholder).foregroundStyle(HydraColors.placeholder),
                    axis: .vertical
                )
                .lineLimit(1...5)
                .textInputAutocapitalization(.sentences)
                .font(HydraFont.body)
                .foregroundStyle(HydraColors.muted)
                .tint(HydraColors.muted)
                .focused($focused)
                .disabled(!canSend)
                .padding(.vertical, 8)
                .frame(minHeight: barHeight - 12)
                .padding(.leading, 16)
                .padding(.vertical, 6)
                Button {
                    if emojiPanelOpen {
                        focusField()
                    } else {
                        emojiPanelOpen = true
                        focused = false
                    }
                } label: {
                    HydraIconImage(emojiPanelOpen ? .keyboard : .smile)
                        .font(.title3)
                        .frame(width: controlSize, height: controlSize)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(canSend ? HydraColors.secondary : HydraColors.disabled)
                .disabled(!canSend)
                .accessibilityLabel(emojiPanelOpen ? "Show keyboard" : "Add emoji")
                .padding(.bottom, (barHeight - controlSize) / 2)
                if showSend {
                    SendButton(
                        enabled: canSend && (!draft.isBlankText || !images.isEmpty),
                        sendable: sendable,
                        cooldownSeconds: cooldownSeconds,
                        cooldownProgress: cooldownProgress,
                        size: controlSize,
                        onClick: model.send
                    )
                    .padding(.bottom, (barHeight - controlSize) / 2)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .padding(.trailing, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.interactive(), in: shape)
        .overlay {
            if overLimit { shape.strokeBorder(HydraColors.error, lineWidth: 1.5).allowsHitTesting(false) }
        }
        .animation(HydraMotion.animation(HydraMotion.morph, reduceMotion: reduceMotion), value: showSend)
        .animation(HydraMotion.animation(HydraMotion.standard, reduceMotion: reduceMotion), value: images.map(\.id))
        .keyframeAnimator(initialValue: CGFloat(0), trigger: model.composerShakes) { [still = reduceMotion] content, x in
            content.offset(x: still ? 0 : x)
        } keyframes: { _ in
            for x in [8, -8, 6, -6, 3, 0] as [CGFloat] { LinearKeyframe(x, duration: 0.04) }
        }
        .sensoryFeedback(.error, trigger: model.composerShakes)
    }
}

private extension String {
    var isBlankText: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

private struct SendButton: View {
    let enabled: Bool
    let sendable: Bool
    let cooldownSeconds: Int
    let cooldownProgress: Double
    let size: CGFloat
    let onClick: @MainActor () -> Void

    var body: some View {
        let ready = cooldownSeconds == 0 && sendable
        Button(action: onClick) {
            ZStack {
                if cooldownSeconds > 0 {
                    Circle()
                        .stroke(HydraColors.track, lineWidth: 2.5)
                    Circle()
                        .trim(from: 0, to: cooldownProgress)
                        .stroke(HydraColors.error, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(verbatim: "\(cooldownSeconds)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(HydraColors.errorText)
                } else {
                    Image(systemName: "arrow.up")
                        .font(.body.weight(.bold))
                        .foregroundStyle(ready ? HydraColors.background : HydraColors.secondary)
                }
            }
            .padding(cooldownSeconds > 0 ? 4 : 0)
            .frame(width: size, height: size)
            .background(ready ? HydraColors.muted : HydraColors.surfaceHighest, in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel("Send message")
    }
}

/// The message you're replying to, above the field. Tapping it scrolls to the message.
private struct ReplyStrip: View {
    let replyTo: ChatMessage
    let friendName: String
    let onShow: @MainActor () -> Void
    let onCancel: @MainActor () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: onShow) {
                HStack(spacing: 10) {
                    HydraIconImage(.reply)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(HydraColors.secondary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Replying to \(Text(replyTo.fromMe ? "yourself" : friendName).bold().foregroundStyle(HydraColors.muted))")
                            .font(.caption)
                            .foregroundStyle(HydraColors.secondary)
                            .lineLimit(1)
                        Text(replyTo.text.isEmpty ? chatImagesLabel(replyTo.images.count) : replyTo.text)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(HydraColors.body)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Show the message you're replying to")
            Button(action: onCancel) {
                HydraIconImage(.close)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(HydraColors.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cancel reply")
        }
        .padding(.leading, 14)
        .padding(.vertical, 2)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18, style: .continuous))
    }
}

private struct HintLine: View {
    let hint: ComposerHint?
    let counter: String?
    let counterError: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            HStack(spacing: 6) {
                if let hint {
                    switch hint.kind {
                    case .typing: RecentTypingDots(color: HydraColors.secondary)
                    case .offline: HydraIconImage(.zzz).font(.caption2).foregroundStyle(HydraColors.secondary)
                    case .plain: EmptyView()
                    }
                    Text(hint.text)
                        .font(.caption)
                        .foregroundStyle(hint.error ? HydraColors.errorText : HydraColors.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let counter {
                Text(counter)
                    .font(counterError ? .caption.weight(.bold).monospacedDigit() : .caption.monospacedDigit())
                    .foregroundStyle(counterError ? HydraColors.errorText : HydraColors.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
