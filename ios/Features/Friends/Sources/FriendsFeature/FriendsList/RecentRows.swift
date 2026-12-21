import SwiftUI
import HydraDesign
import HydraData
import HydraModel
import HydraUI

// The Recent section's rows: Android's MessagesList.kt (`ConversationRow`, `OlderLoading`,
// `OlderFailed`, `listTime`) and OfficialChat.kt (`OfficialConversationRow`) as the Friends tab
// draws them.

/// Today: the time. Yesterday, this week's day names, then dates, in the device's language as
/// Kotlin's `Locale.getDefault()` patterns are (not the app's English with the region's order).
func recentListTime(
    _ millis: Int64,
    now: Date = Date(),
    calendar: Calendar = .current,
    locale: Locale = DeviceLocale.current,
    timeLocale: Locale = .autoupdatingCurrent
) -> String {
    guard millis > 0 else { return "" }
    let date = Date(epochMillis: millis)
    let today = calendar.startOfDay(for: now)
    let day = calendar.startOfDay(for: date)
    let daysAgo = calendar.dateComponents([.day], from: day, to: today).day ?? 0
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    switch daysAgo {
    case 0:
        // `DateFormat.getTimeFormat`: the person's 12/24-hour setting, which only `Locale.current` carries.
        formatter.locale = timeLocale
        formatter.timeStyle = .short
        formatter.dateStyle = .none
    case 1:
        return String(localized: "Yesterday", bundle: #bundle)
    case 2..<7:
        formatter.setLocalizedDateFormatFromTemplate("EEE")
    default:
        let sameYear = calendar.component(.year, from: date) == calendar.component(.year, from: now)
        formatter.setLocalizedDateFormatFromTemplate(sameYear ? "MMMd" : "yMMMd")
    }
    return formatter.string(from: date)
}

/// "Image" or "3 images", Android's `chat_images` plural.
func chatImagesLabel(_ count: Int) -> String {
    String(localized: "\(count) images", bundle: #bundle)
}

/// "1 new message" / "3 new messages", Android's `messages_new` plural.
func newMessagesLabel(_ count: Int) -> String {
    String(localized: "\(count) new messages", bundle: #bundle)
}

struct RecentConversationRow: View {
    let item: RecentConversation
    let onClick: () -> Void

    var body: some View {
        let conversation = item.conversation
        let unread = conversation.unreadCount
        let name = conversation.friend.displayName
        let preview = previewText
        let description = unread > 0 ? String(localized: "\(name), \(unread) unread", bundle: #bundle) : name
        Button(action: onClick) {
            HStack(spacing: 16) {
                UserAvatar(
                    user: conversation.friend,
                    size: 48,
                    presence: item.presence,
                    cornerRadius: HydraRadius.small,
                    shared: true
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(HydraFont.bodyLarge.weight(unread > 0 ? .bold : .semibold))
                        .foregroundStyle(HydraColors.muted)
                        .lineLimit(1)
                    if let preview {
                        Text(preview)
                            .font(HydraFont.bodySmall)
                            .foregroundStyle(unread > 0 ? HydraColors.body : HydraColors.placeholder)
                            .lineLimit(1)
                    } else {
                        HStack(spacing: 6) {
                            RecentTypingDots(color: HydraColors.successText)
                            Text("typing…", bundle: #bundle)
                                .font(HydraFont.bodySmall.weight(.medium))
                                .foregroundStyle(HydraColors.successText)
                        }
                    }
                }
                Spacer(minLength: 0)
                RecentTrailing(time: recentListTime(conversation.lastMessageAt), unread: unread)
            }
            .padding(.leading, 8)
            .padding(.trailing, 16)
            .frame(minHeight: 72)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([description, preview].compactMap { $0 }.joined(separator: ". "))
        .accessibilityAddTraits(.isButton)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
    }

    /// Nil while they type.
    private var previewText: String? {
        if item.typing { return nil }
        let conversation = item.conversation
        guard let last = conversation.lastMessage else { return newMessagesLabel(conversation.unreadCount) }
        let text: String
        if last.hidden {
            text = String(localized: "Message removed for breaking chat rules", bundle: #bundle)
        } else if last.text.isEmpty && last.imageCount > 0 {
            text = chatImagesLabel(last.imageCount)
        } else {
            text = last.text
        }
        return last.fromMe ? String(localized: "You: \(text)", bundle: #bundle) : text
    }
}

struct RecentOfficialRow: View {
    let official: RecentOfficial
    let time: String
    let onClick: () -> Void

    var body: some View {
        let unread = official.unreadCount
        let last = official.last
        let preview = if last.text.isEmpty && !last.images.isEmpty {
            chatImagesLabel(last.images.count)
        } else if last.text.isEmpty {
            String(localized: "Announcements from the Hydra team", bundle: #bundle)
        } else {
            String(last.text.split(separator: "\n", omittingEmptySubsequences: false).first ?? "")
        }
        let name = String(localized: "Hydra", bundle: #bundle)
        let description = unread > 0 ? String(localized: "\(name), \(unread) unread", bundle: #bundle) : name
        Button(action: onClick) {
            HStack(spacing: 16) {
                RecentOfficialAvatar(size: 48)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(name)
                            .font(HydraFont.bodyLarge.weight(unread > 0 ? .bold : .semibold))
                            .foregroundStyle(HydraColors.muted)
                            .lineLimit(1)
                        HydraIconImage(.checkCircle, size: 14, relativeTo: .caption)
                            .font(.caption)
                            .foregroundStyle(HydraColors.muted)
                            .accessibilityLabel(String(localized: "Official Hydra account", bundle: #bundle))
                    }
                    Text(preview)
                        .font(HydraFont.bodySmall)
                        .foregroundStyle(unread > 0 ? HydraColors.body : HydraColors.placeholder)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                RecentTrailing(time: time, unread: unread)
            }
            .padding(.leading, 8)
            .padding(.trailing, 16)
            .frame(minHeight: 72)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(description). \(preview)")
        .accessibilityAddTraits(.isButton)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
    }
}

/// The official account's avatar: the Hydra mark on a dark tile.
struct RecentOfficialAvatar: View {
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(HydraColors.surfaceLow)
            .frame(width: size, height: size)
            .overlay {
                HydraIconImage(.hydraLogo, size: size * 0.5)
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}

/// Time over an unread count.
private struct RecentTrailing: View {
    let time: String
    let unread: Int

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Text(time)
                .font(HydraFont.labelMedium.weight(unread > 0 ? .semibold : .regular))
                .foregroundStyle(unread > 0 ? HydraColors.muted : HydraColors.placeholder)
            ZStack {
                if unread > 0 { CountBadge(min(unread, CountBadge.max)) }
            }
            .frame(minHeight: 20)
        }
    }
}

/// Three dots that bob while a friend types; still under Reduce Motion.
struct RecentTypingDots: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            HStack(spacing: 3) {
                ForEach([1.0, 0.7, 0.4], id: \.self) { alpha in
                    Circle().fill(color.opacity(alpha)).frame(width: 4, height: 4)
                }
            }
            .accessibilityHidden(true)
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { index in
                        // 400 ms up and back, each dot 150 ms after the one before.
                        let phase = ((t - Double(index) * 0.15) / 0.4).truncatingRemainder(dividingBy: 2)
                        let lift = phase < 0 ? 0 : (phase <= 1 ? phase : 2 - phase)
                        Circle()
                            .fill(color)
                            .frame(width: 4, height: 4)
                            .opacity(0.4 + 0.6 * lift)
                            .offset(y: -3 * lift)
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }
}

struct RecentOlderLoading: View {
    var body: some View {
        ProgressView()
            .tint(HydraColors.muted)
            .frame(maxWidth: .infinity, minHeight: 48)
            .accessibilityLabel(String(localized: "Loading older conversations", bundle: #bundle))
    }
}

struct RecentOlderFailed: View {
    var message: String?
    let onRetry: () -> Void

    var body: some View {
        HStack {
            Text(message ?? String(localized: "Couldn't load older conversations", bundle: #bundle))
                .font(HydraFont.bodySmall)
                .foregroundStyle(HydraColors.secondary)
            Button(String(localized: "Retry", bundle: #bundle), action: onRetry)
                .hydraButton(.text(color: HydraColors.muted))
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .padding(.horizontal, 16)
    }
}
