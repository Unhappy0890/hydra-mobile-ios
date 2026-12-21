import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

private let aheadColor = Color(hex: 0xFF6B81)
private let behindColor = Color(hex: 0x4ADE80)
private let avatarArea: CGFloat = 104
private let lineTop: CGFloat = 51.5
private let nearChipShift: CGFloat = 9
private let sidePadding: CGFloat = 24
private let edgeFade: CGFloat = 28

private struct Line {
    var color: Color
    var dashed = false

    static let quiet = Line(color: Color(hex: 0xFFFFFF, opacity: 31.0 / 255))
    static let dashed = Line(color: Color(hex: 0xFFFFFF, opacity: 56.0 / 255), dashed: true)
    static let nearAhead = Line(color: aheadColor.opacity(0.5))
    static let nearBehind = Line(color: behindColor.opacity(0.5))
}

/// The viewer among the players just ahead of and behind them, joined by the gaps between: scrolls
/// sideways, centred on the viewer, and fades out at both ends. Android's `BoardTimeline`.
struct BoardTimeline: View {
    let timeline: Timeline
    let metric: LeaderboardMetric
    let onPlayerClick: (LeaderboardUser) -> Void

    @ScaledMetric(relativeTo: .subheadline) private var stretch: CGFloat = 1
    @State private var width: CGFloat = 0
    /// The finger is moving the row, or it's coasting after one: centring on the viewer stays quiet.
    @State private var scrolling = false

    var body: some View {
        let playerWidth = 96 * stretch
        let linkWidth = 64 * stretch
        let edgeWidth = 104 * stretch
        let step = playerWidth + linkWidth
        let edgeSpan = edgeWidth + linkWidth
        let before = step * CGFloat(timeline.ahead.count) + (timeline.aheadCount > 0 ? edgeSpan : 0)
        let after = step * CGFloat(timeline.behind.count) + (timeline.behindCount > 0 ? edgeSpan : 0)
        let centered = (width - playerWidth) / 2
        let startPadding = max(centered - before, sidePadding)
        let notches = Self.notches(
            timeline: timeline, startPadding: startPadding, playerWidth: playerWidth,
            linkWidth: linkWidth, edgeWidth: edgeWidth
        )
        let viewerNotch = timeline.ahead.count + (timeline.aheadCount > 0 ? 1 : 0)
        // A horizontal scroll view takes its content's height, so names, values and ranks keep
        // their lines at every text size; only the width is read from the container.
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    nodes(playerWidth: playerWidth, linkWidth: linkWidth, edgeWidth: edgeWidth)
                }
                .padding(.leading, startPadding)
                .padding(.trailing, max(centered - after, sidePadding))
                .padding(.vertical, 8)
            }
            .scrollIndicators(.hidden)
            // Scrolling steps through the nodes like notches: a tick as each one reaches the
            // middle, a tap for yours.
            .onScrollGeometryChange(for: Int.self) { geometry in
                Self.notch(at: geometry.contentOffset.x + geometry.containerSize.width / 2, in: notches)
            } action: { _, notch in
                guard scrolling else { return }
                if notch == viewerNotch { HydraHaptics.tap() } else { HydraHaptics.tick() }
            }
            .onScrollPhaseChange { _, phase in
                scrolling = phase == .tracking || phase == .interacting || phase == .decelerating
            }
            .onChange(of: width) { reader.scrollTo("viewer", anchor: .center) }
        }
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: edgeFade)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: edgeFade)
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    @ViewBuilder private func nodes(playerWidth: CGFloat, linkWidth: CGFloat, edgeWidth: CGFloat) -> some View {
        if timeline.aheadCount > 0 {
            EdgeNode(count: timeline.aheadCount, label: String(localized: "people ahead", bundle: #bundle), faces: timeline.aheadFaces, width: edgeWidth, left: nil, right: .dashed)
            Color.clear.frame(width: linkWidth, height: avatarArea).nodeLines(left: .dashed, right: .dashed)
        }
        ForEach(Array(timeline.ahead.enumerated()), id: \.element.user.id) { index, player in
            let near = index == timeline.ahead.count - 1
            let line: Line = near ? .nearAhead : .quiet
            let left: Line? = index > 0 ? .quiet : timeline.aheadCount > 0 ? .dashed : nil
            PlayerNode(player: player, metric: metric, width: playerWidth, left: left, right: line, isViewer: false) { onPlayerClick(player.user) }
            GapLink(gap: gap(player), metric: metric, width: linkWidth, line: line, color: aheadColor, near: near, chipShift: -nearChipShift)
        }
        PlayerNode(
            player: timeline.mine, metric: metric, width: playerWidth,
            left: timeline.ahead.isEmpty ? nil : .nearAhead,
            right: timeline.behind.isEmpty ? nil : .nearBehind,
            isViewer: true
        ) { onPlayerClick(timeline.mine.user) }
        .id("viewer")
        ForEach(Array(timeline.behind.enumerated()), id: \.element.user.id) { index, player in
            let near = index == 0
            let line: Line = near ? .nearBehind : .quiet
            let right: Line? = index < timeline.behind.count - 1 ? .quiet : timeline.behindCount > 0 ? .dashed : nil
            GapLink(gap: gap(player), metric: metric, width: linkWidth, line: line, color: behindColor, near: near, chipShift: nearChipShift)
            PlayerNode(player: player, metric: metric, width: playerWidth, left: line, right: right, isViewer: false) { onPlayerClick(player.user) }
        }
        if timeline.behindCount > 0 {
            Color.clear.frame(width: linkWidth, height: avatarArea).nodeLines(left: .dashed, right: .dashed)
            EdgeNode(count: timeline.behindCount, label: String(localized: "people behind", bundle: #bundle), faces: timeline.behindFaces, width: edgeWidth, left: .dashed, right: nil)
        }
    }

    /// Where each node's middle sits in the scrolled row, the edges included.
    nonisolated static func notches(timeline: Timeline, startPadding: CGFloat, playerWidth: CGFloat, linkWidth: CGFloat, edgeWidth: CGFloat) -> [CGFloat] {
        let step = playerWidth + linkWidth
        let players = timeline.ahead.count + 1 + timeline.behind.count
        let first = startPadding + (timeline.aheadCount > 0 ? edgeWidth + linkWidth : 0)
        var notches: [CGFloat] = []
        if timeline.aheadCount > 0 { notches.append(startPadding + edgeWidth / 2) }
        for index in 0..<players { notches.append(first + step * CGFloat(index) + playerWidth / 2) }
        if timeline.behindCount > 0 {
            notches.append(first + step * CGFloat(players - 1) + playerWidth + linkWidth + edgeWidth / 2)
        }
        return notches
    }

    /// The notch nearest `x`.
    nonisolated static func notch(at x: CGFloat, in notches: [CGFloat]) -> Int {
        notches.indices.min { abs(notches[$0] - x) < abs(notches[$1] - x) } ?? 0
    }

    private func gap(_ player: LeaderboardEntry) -> Int64 {
        abs(metric.kind.amount(player.value) - metric.kind.amount(timeline.mine.value))
    }
}

private struct PlayerNode: View {
    let player: LeaderboardEntry
    let metric: LeaderboardMetric
    let width: CGFloat
    let left: Line?
    let right: Line?
    let isViewer: Bool
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            VStack(spacing: 4) {
                ZStack {
                    if isViewer { ViewerAvatar(user: player.user) } else { PlayerAvatar(user: player.user, size: 60) }
                }
                .frame(height: avatarArea)
                Text(player.user.displayName)
                    .font(Font.callout.weight(isViewer ? .bold : .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.top, 10)
                Text(metricValue(metric, player.value))
                    .font(HydraFont.titleSmall)
                    .foregroundStyle(HydraColors.muted)
                    .multilineTextAlignment(.center)
                RankText(text: rankText(player.rank), rank: player.rank, font: HydraFont.labelMedium.weight(.regular), color: BoardStyle.dimmed)
            }
            .frame(width: width)
            .nodeLines(left: left, right: right)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

private struct PlayerAvatar: View {
    let user: LeaderboardUser
    let size: CGFloat

    var body: some View {
        UserAvatar(user: user.toSummary(), size: size)
            .overlay(BoardStyle.rowShape.strokeBorder(BoardStyle.rowHighlight, lineWidth: 1))
            .shadow(color: .black.opacity(0.55), radius: 7, y: 6)
    }
}

private struct ViewerAvatar: View {
    let user: LeaderboardUser
    private let ring = RoundedRectangle(cornerRadius: 7, style: .continuous)

    var body: some View {
        PlayerAvatar(user: user, size: 84)
            .padding(6)
            .background(HydraColors.background, in: ring)
            .overlay(ring.strokeBorder(HydraColors.muted, lineWidth: 3))
            .overlay(alignment: .bottom) {
                YouChip(contentPadding: EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10))
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
                    .offset(y: 8)
            }
    }
}

private struct GapLink: View {
    let gap: Int64
    let metric: LeaderboardMetric
    let width: CGFloat
    let line: Line
    let color: Color
    let near: Bool
    let chipShift: CGFloat

    var body: some View {
        Text(gap == 0 ? String(localized: "Tied", bundle: #bundle) : metricAmount(metric, gap))
            .font(HydraFont.labelSmall.weight(.bold))
            .foregroundStyle(color.opacity(near ? 1 : 0.7))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(HydraColors.background.mix(with: color, by: near ? 0.16 : 0.08), in: .capsule)
            .offset(x: near ? chipShift : 0)
            .frame(width: width, height: avatarArea)
            .nodeLines(left: line, right: line)
            .zIndex(1)
    }
}

private struct EdgeNode: View {
    let count: Int
    let label: String
    let faces: [LeaderboardUser]
    let width: CGFloat
    let left: Line?
    let right: Line?

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
                shape.fill(HydraColors.background)
                shape.inset(by: 0.5).stroke(Line.dashed.color, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                if faces.isEmpty {
                    HydraIconImage(.friends, size: 22).foregroundStyle(BoardStyle.dimmed)
                } else {
                    HStack(spacing: -9) {
                        ForEach(Array(faces.enumerated()), id: \.element.id) { index, face in
                            UserAvatar(user: face.toSummary(), size: 19, cornerRadius: 3)
                                .padding(1.5)
                                .background(HydraColors.background, in: BoardStyle.rowShape)
                                .opacity(index == 1 ? 0.75 : 0.55)
                        }
                    }
                }
            }
            .frame(width: 60, height: 60)
            .frame(height: avatarArea)
            Text(groupedInt(count)).font(Font.callout.weight(.bold)).foregroundStyle(.white).padding(.top, 10)
            Text(label).font(HydraFont.labelMedium.weight(.regular)).foregroundStyle(BoardStyle.dimmed).multilineTextAlignment(.center)
        }
        .frame(width: width)
        .nodeLines(left: left, right: right)
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    /// The line through the avatars' middle: `left` from the left edge to the centre, `right` from
    /// the centre to the right edge.
    func nodeLines(left: Line?, right: Line?) -> some View {
        background {
            Canvas { context, size in
                func segment(_ line: Line, from: CGFloat, to: CGFloat) {
                    var path = Path()
                    path.move(to: CGPoint(x: from, y: lineTop))
                    path.addLine(to: CGPoint(x: to, y: lineTop))
                    context.stroke(path, with: .color(line.color), style: StrokeStyle(lineWidth: 1, dash: line.dashed ? [4, 4] : []))
                }
                if let left { segment(left, from: 0, to: size.width / 2) }
                if let right { segment(right, from: size.width / 2, to: size.width) }
            }
            .allowsHitTesting(false)
        }
    }
}
