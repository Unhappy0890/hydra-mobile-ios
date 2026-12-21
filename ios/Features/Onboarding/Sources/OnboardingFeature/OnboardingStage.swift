import SwiftUI
import HydraDesign
import HydraModel
import HydraUI

private let chipSurface = Color(hex: 0x121212)
private let chipBorder = Color.white.opacity(0.16)
private let hairline = Color.white.opacity(0.1)
private let youSoft = Color(hex: 0x3A3A3D)
private let stageSize = CGSize(width: StageFrame.stageWidth, height: StageFrame.stageHeight)
private let squaresFade = 800.0
private let friendsFade = 700.0
private let connectFade = 600.0
private let connectDelay = 150.0

struct OnboardingStage: View {
    let step: Int
    let games: [Game]
    let clock: StageClock
    let frame: StageFrame
    let width: Double

    var body: some View {
        if frame.isRoomy {
            let scale = frame.scale
            let height = frame.height / scale
            ZStack(alignment: .top) {
                StagePlate()
                StageSquares(step: step, clock: clock)
                FriendsOrbit(step: step, games: games, clock: clock)
                ConnectFlow(step: step, clock: clock)
            }
            .frame(width: width / scale, height: height, alignment: .top)
            .clipped()
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: min(88 / height, 1)),
                        .init(color: .black, location: min(312 / height, 1)),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .environment(\.layoutDirection, .leftToRight)
            .dynamicTypeSize(.large)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: width, height: frame.height, alignment: .topLeading)
            .offset(y: frame.stageTop)
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct StagePlate: View {
    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: 216)
            let cell = 16.0
            for row in -15...15 {
                for column in -14...14 {
                    let x = (Double(column) + 0.06) * cell
                    let y = Double(row) * cell
                    let distance = hypot(x / 215, y / 236)
                    let alpha = 0.07 * min(max((1 - distance) / 0.7, 0), 1)
                    guard alpha > 0 else { continue }
                    let dot = CGRect(center: CGPoint(x: center.x + x, y: center.y + y), size: CGSize(width: 2.2, height: 2.2))
                    context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(alpha)))
                }
            }
            let light = CGPoint(x: size.width / 2, y: 130)
            var glow = context
            glow.scale(1, 190.0 / 260.0, around: light)
            let radius = 239.0
            glow.fill(
                Path(ellipseIn: CGRect(center: light, size: CGSize(width: radius * 2, height: radius * 2))),
                with: .radialGradient(Gradient(colors: [.white.opacity(0.08), .clear]), center: light, startRadius: 0, endRadius: radius)
            )
        }
    }
}

private struct StageSquares: View {
    let step: Int
    let clock: StageClock

    var body: some View {
        LiveWhile(active: step >= 2, linger: squaresFade) { live in
            let time = live ? clock.time : 0
            Canvas { context, size in
                square(in: context, center: CGPoint(x: size.width / 2, y: 216), side: 320, degrees: 12 + turn(time, 60_000), alpha: 0.06)
                square(in: context, center: CGPoint(x: size.width / 2, y: 216), side: 220, degrees: 28 - turn(time, 48_000), alpha: 0.09)
            }
        }
        .opacity(step >= 2 ? 0.3 : 0)
        .animation(.standard(squaresFade), value: step >= 2)
    }

    private func square(in context: GraphicsContext, center: CGPoint, side: Double, degrees: Double, alpha: Double) {
        var context = context
        context.rotate(by: .degrees(degrees), around: center)
        let rect = CGRect(center: center, size: CGSize(width: side, height: side))
        context.stroke(Path(rect), with: .color(.white.opacity(alpha)), lineWidth: 1)
    }
}

private struct LiveWhile<Content: View>: View {
    let active: Bool
    let linger: Double
    @ViewBuilder let content: (Bool) -> Content
    @State private var live = false

    var body: some View {
        content(live)
            .task(id: active) {
                if active {
                    live = true
                } else if live {
                    try? await Task.sleep(for: .milliseconds(Int(linger)))
                    if !Task.isCancelled { live = false }
                }
            }
    }
}

struct Ring {
    let radius: Double
    let period: Double
    let direction: Double
    let dashed: Bool
    let people: [Person]

    func turn(_ time: Double) -> Double {
        direction * OnboardingFeature.turn(time, period)
    }

    func place(_ person: Person, at time: Double) -> CGPoint {
        let angle = (person.angle + turn(time)) * .pi / 180
        return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
    }
}

struct Person: Identifiable {
    let pattern: Int
    let angle: Double
    var online = false
    var badge: Badge?
    var chip: Chip?

    var id: Int { pattern }
}

enum Badge: Int {
    case featured, second, third, trophy
}

enum Chip: CaseIterable {
    case playing, achievement, session
}

enum Orbit {
    static let rings = [
        Ring(radius: 92, period: 44_000, direction: 1, dashed: false, people: [
            Person(pattern: 0x1A3B0, angle: 200, online: true, badge: .featured, chip: .playing),
            Person(pattern: 0xEB1DD, angle: 20, badge: .trophy, chip: .achievement),
        ]),
        Ring(radius: 148, period: 68_000, direction: -1, dashed: true, people: [
            Person(pattern: 0x75C05, angle: 300, badge: .second, chip: .session),
            Person(pattern: 0xCE25D, angle: 70, online: true, badge: .third),
            Person(pattern: 0x59457, angle: 160),
        ]),
        Ring(radius: 212, period: 96_000, direction: 1, dashed: false, people: [
            Person(pattern: 0x2B529, angle: 240, online: true),
            Person(pattern: 0xDF64B, angle: 330),
            Person(pattern: 0xA632A, angle: 120, online: true),
            Person(pattern: 0x342D3, angle: 30),
        ]),
    ]
    static let youPattern = 0xE6F49
    static let avatarHalf = 20.0
    static let youHalf = 38.0
    static let chipTop = 28.0
    static let chipSpace = 6.0
    static let chipNudge = 22.0
    static let innerChip = CGSize(width: 100, height: 42)

    static func chipBounds(avatar: CGPoint, chip: CGSize) -> CGRect {
        let half = chip.width / 2
        let wanted = half + youHalf + chipSpace - abs(avatar.x)
        let distance = hypot(avatar.x, avatar.y)
        let allowed = distance > 0 ? chipNudge * abs(avatar.x) / distance : 0
        let nudge = min(max(wanted, 0), max(allowed, 0))
        let edge = StageFrame.stageWidth / 2 - chipSpace - half
        let x = min(max(avatar.x + (avatar.x < 0 ? -nudge : nudge), -edge), edge)
        return CGRect(x: x - half, y: avatar.y + chipTop, width: chip.width, height: chip.height)
    }

    static func chipRoom(ring: Int, chip: CGRect, time: Double) -> Double {
        let inner = rings[0]
        if ring == 0 {
            return gap(chip, CGRect(center: .zero, size: CGSize(width: youHalf * 2, height: youHalf * 2)))
        }
        return inner.people.map { person in
            let avatar = inner.place(person, at: time)
            let face = CGRect(center: avatar, size: CGSize(width: avatarHalf * 2, height: avatarHalf * 2))
            return min(gap(chip, face), gap(chip, chipBounds(avatar: avatar, chip: innerChip)))
        }.min() ?? 0
    }

    private static func gap(_ a: CGRect, _ b: CGRect) -> Double {
        max(b.minX - a.maxX, a.minX - b.maxX, max(b.minY - a.maxY, a.minY - b.maxY))
    }
}

private struct FriendsOrbit: View {
    let step: Int
    let games: [Game]
    let clock: StageClock
    @State private var start = 0.0
    @State private var chipSizes: [Chip: CGSize] = [:]

    var body: some View {
        let shown = Array(games.sorted { $0.title.count < $1.title.count }.prefix(Badge.trophy.rawValue))
        LiveWhile(active: step == 2, linger: friendsFade) { live in
            let time = live ? clock.time - start : 0
            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    for ring in Orbit.rings {
                        var context = context
                        context.rotate(by: .degrees(ring.turn(time)), around: center)
                        let circle = Path(ellipseIn: CGRect(center: center, size: CGSize(width: ring.radius * 2, height: ring.radius * 2)))
                        context.stroke(
                            circle,
                            with: .color(.white.opacity(ring.dashed ? 0.12 : 0.08)),
                            style: StrokeStyle(lineWidth: 1, dash: ring.dashed ? [3, 3] : [])
                        )
                    }
                }
                ForEach(Orbit.rings.indices, id: \.self) { index in
                    ForEach(Orbit.rings[index].people) { person in
                        let place = Orbit.rings[index].place(person, at: time)
                        FriendAvatar(person: person, games: shown)
                            .offset(x: place.x, y: place.y)
                    }
                }
                ForEach(Orbit.rings.indices, id: \.self) { index in
                    ForEach(Orbit.rings[index].people.filter { $0.chip != nil }) { person in
                        if let chip = person.chip {
                            let size = chipSizes[chip] ?? Orbit.innerChip
                            let bounds = Orbit.chipBounds(avatar: Orbit.rings[index].place(person, at: time), chip: size)
                            FriendChip(chip: chip, games: shown)
                                .onGeometryChange(for: CGSize.self, of: \.size) { chipSizes[chip] = $0 }
                                .opacity(min(max(Orbit.chipRoom(ring: index, chip: bounds, time: time) / Orbit.chipSpace, 0), 1))
                                .offset(x: bounds.midX, y: bounds.midY)
                        }
                    }
                }
                You()
            }
            .frame(width: stageSize.width, height: stageSize.height)
            .onChange(of: live) { _, isLive in
                if isLive { start = clock.time }
            }
        }
        .scaleEffect(step < 2 ? 0.7 : step == 2 ? 1 : 1.3)
        .animation(.stage(1_100), value: step)
        .opacity(step == 2 ? 1 : 0)
        .animation(.standard(friendsFade), value: step == 2)
        .frame(width: stageSize.width, height: stageSize.height)
    }
}

private struct FriendAvatar: View {
    let person: Person
    let games: [Game]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        shape
            .fill(HydraColors.surfaceLow)
            .shadow(color: .black.opacity(0.55), radius: 12, y: 10)
            .overlay { shape.strokeBorder(hairline, lineWidth: 1) }
            .overlay { IdentityPattern(pattern: person.pattern, main: HydraColors.body, soft: HydraColors.placeholder, inset: 7) }
            .frame(width: 40, height: 40)
            .overlay(alignment: .topTrailing) {
                if person.online {
                    Circle()
                        .fill(HydraColors.muted)
                        .padding(2)
                        .background(HydraColors.surfaceLowest, in: .circle)
                        .frame(width: 12, height: 12)
                        .offset(x: 4, y: -4)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                switch person.badge {
                case .trophy:
                    HydraIconImage(.trophy, size: 12)
                        .foregroundStyle(HydraColors.surfaceLowest)
                        .frame(width: 20, height: 20)
                        .background(HydraColors.muted, in: .rect(cornerRadius: 6))
                        .padding(2)
                        .background(HydraColors.surfaceLowest, in: .rect(cornerRadius: 8))
                        .offset(x: 11, y: 9)
                case let badge?:
                    if let game = games.element(at: badge.rawValue) {
                        CoverBadge(game: game)
                            .offset(x: 12, y: 10)
                    }
                case nil:
                    EmptyView()
                }
            }
    }
}

private struct CoverBadge: View {
    let game: Game
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Color.clear
            }
        }
        .frame(width: 18, height: 26)
        .clipShape(.rect(cornerRadius: 3))
        .padding(2)
        .background(HydraColors.surfaceLowest, in: .rect(cornerRadius: 5))
        .opacity(image == nil ? 0 : 1)
        .task(id: game.id) {
            for url in steamCoverUrls(game.coverUrl, preferSmall: true) {
                guard let request = RemoteImageRequest(url),
                      let loaded = try? await RemoteImageLoader.shared.image(for: request)
                else { continue }
                image = loaded
                return
            }
        }
    }
}

private struct FriendChip: View {
    let chip: Chip
    let games: [Game]

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        CappedWidth(width: 132) {
            VStack(spacing: 0) {
                Text(name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(HydraColors.muted)
                    .lineLimit(1)
                switch chip {
                case .playing:
                    ChipLine(text: games.first?.title ?? String(localized: "Playing now", bundle: #bundle))
                case .achievement:
                    ChipLine(text: String(localized: "New achievement", bundle: #bundle))
                case .session:
                    HStack(spacing: 0) {
                        if let title = games.element(at: 1)?.title {
                            ChipLine(text: title)
                            ChipLine(text: String(localized: " · 3h 40m", bundle: #bundle)).layoutPriority(1)
                        } else {
                            ChipLine(text: String(localized: "3h 40m", bundle: #bundle))
                        }
                    }
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
        }
        .background {
            shape.fill(chipSurface.opacity(0.92)).shadow(color: .black.opacity(0.55), radius: 12, y: 10)
        }
        .overlay { shape.strokeBorder(HydraColors.border, lineWidth: 1) }
    }

    private var name: String {
        switch chip {
        case .playing: "Mariana"
        case .achievement: "kaique"
        case .session: "Luma"
        }
    }
}

private struct CappedWidth: Layout {
    let width: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let capped = ProposedViewSize(width: min(proposal.width ?? width, width), height: proposal.height)
        return subviews.first?.sizeThatFits(capped) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

private struct ChipLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(HydraColors.placeholder)
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(height: 14)
    }
}

private struct You: View {
    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 18)
                .fill(HydraColors.surfaceLowest.opacity(0.9))
                .frame(width: 76, height: 76)
                .frame(maxHeight: .infinity)
            RoundedRectangle(cornerRadius: 12)
                .fill(HydraColors.muted)
                .shadow(color: .white.opacity(0.18), radius: 20)
                .overlay { IdentityPattern(pattern: Orbit.youPattern, main: HydraColors.surfaceLowest, soft: youSoft, inset: 9) }
                .frame(width: 64, height: 64)
                .frame(maxHeight: .infinity)
            Text("You", bundle: #bundle)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(HydraColors.surfaceLowest)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(HydraColors.muted, in: .rect(cornerRadius: 6))
                .offset(y: 258)
        }
        .frame(width: stageSize.width, height: stageSize.height)
    }
}

private struct IdentityPattern: View {
    let pattern: Int
    let main: Color
    let soft: Color
    let inset: Double

    static let cells = 5
    static let seam = 0.25

    var body: some View {
        Canvas { context, size in
            let cell = (size.width - 2 * inset) / Double(Self.cells)
            for row in 0..<Self.cells {
                let color = (pattern >> (15 + row)) & 1 == 1 ? soft : main
                for column in 0..<Self.cells {
                    let mirrored = min(column, Self.cells - 1 - column)
                    guard (pattern >> (row * 3 + mirrored)) & 1 == 1 else { continue }
                    let rect = CGRect(
                        x: inset + Double(column) * cell,
                        y: inset + Double(row) * cell,
                        width: cell + Self.seam,
                        height: cell + Self.seam
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
    }
}

private struct ConnectFlow: View {
    let step: Int
    let clock: StageClock

    var body: some View {
        LiveWhile(active: step == 3, linger: connectFade + connectDelay) { live in
            let time = live ? clock.time : 0
            ZStack(alignment: .top) {
                ConnectLines(time: time)
                Text("Where your games come from", bundle: #bundle)
                    .font(.system(size: 11))
                    .foregroundStyle(HydraColors.placeholder)
                    .lineLimit(1)
                    .frame(height: 15)
                    .offset(y: 82)
                HStack {
                    SourceChip(label: "Steam", width: 92) { HydraIconImage(.steamLibrary, size: 16) }
                    Spacer(minLength: 0)
                    SourceChip(label: "Epic Games", width: 116) { HydraIconImage(.epicLogo, size: 16) }
                    Spacer(minLength: 0)
                    SourceChip(label: String(localized: "Your PC", bundle: #bundle), width: 92) { HydraIconImage(.monitor, size: 16) }
                }
                .frame(width: 324)
                .offset(y: 100)
                HydraPulse(time: time)
                    .offset(y: 195)
                PhoneChip(time: time)
                    .offset(y: 285)
            }
            .frame(width: stageSize.width, height: stageSize.height, alignment: .top)
        }
        .offset(y: step == 3 ? 0 : 16)
        .animation(.stage(900, delay: connectDelay), value: step == 3)
        .opacity(step == 3 ? 1 : 0)
        .animation(.standard(connectFade, delay: connectDelay), value: step == 3)
        .frame(width: stageSize.width, height: stageSize.height)
    }
}

private struct ConnectLines: View {
    let time: Double

    var body: some View {
        Canvas { context, _ in
            let phase = -(time / 500).truncatingRemainder(dividingBy: 1) * 10
            for index in 0..<4 {
                var path = Path()
                switch index {
                case 0, 2:
                    let x = index == 0 ? 79.0 : 311.0
                    path.move(to: CGPoint(x: x, y: 118))
                    path.addCurve(to: CGPoint(x: 195, y: 196), control1: CGPoint(x: x, y: 160), control2: CGPoint(x: 195, y: 152))
                default:
                    path.move(to: CGPoint(x: 195, y: index == 1 ? 118 : 234))
                    path.addLine(to: CGPoint(x: 195, y: index == 1 ? 196 : 288))
                }
                context.stroke(path, with: .color(chipBorder), lineWidth: 1)
                context.stroke(
                    path,
                    with: .color(HydraColors.muted.opacity(0.7)),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .butt, dash: [3, 7], dashPhase: phase)
                )
            }
        }
        .frame(width: stageSize.width, height: stageSize.height)
    }
}

private struct SourceChip<Icon: View>: View {
    let label: String
    let width: Double
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        HStack(spacing: 6) {
            icon()
                .foregroundStyle(HydraColors.muted)
                .frame(width: 16, height: 16)
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(HydraColors.muted)
                .lineLimit(1)
        }
        .padding(.horizontal, 6)
        .frame(width: width, height: 36)
        .background {
            shape.fill(chipSurface).shadow(color: .black.opacity(0.5), radius: 12, y: 10)
        }
        .overlay { shape.strokeBorder(chipBorder, lineWidth: 1) }
    }
}

private struct HydraPulse: View {
    let time: Double

    var body: some View {
        let pulse = Ease.out((time / 2_400).truncatingRemainder(dividingBy: 1))
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(.white.opacity(0.3), lineWidth: 1)
                .scaleEffect(lerp(0.92, 1.25, pulse))
                .opacity(min(max(lerp(0.8, 0, pulse), 0), 1))
            HStack(spacing: 10) {
                Canvas { context, size in
                    HydraMark.draw(in: context, size: size, color: HydraColors.surfaceLowest, eyeColor: HydraColors.muted)
                }
                .frame(width: 20, height: 18)
                Text("Hydra", bundle: #bundle)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(HydraColors.surfaceLowest)
                    .lineLimit(1)
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(HydraColors.muted)
                    .shadow(color: .white.opacity(0.16), radius: 24)
            }
        }
        .frame(width: 116, height: 40)
    }
}

private struct PhoneChip: View {
    let time: Double

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        HStack(spacing: 0) {
            HydraIconImage(.smartphone, size: 16)
                .foregroundStyle(HydraColors.muted)
            VStack(alignment: .leading, spacing: 0) {
                Text("This phone", bundle: #bundle)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(HydraColors.muted)
                Text("Waiting for sign in", bundle: #bundle)
                    .font(.system(size: 11))
                    .foregroundStyle(HydraColors.placeholder)
            }
            .lineLimit(1)
            .padding(.leading, 10)
            .padding(.trailing, 14)
            Canvas { context, size in
                let stroke = 1.5
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: stroke / 2, dy: stroke / 2)
                context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.18)), lineWidth: stroke)
                var arc = Path()
                arc.addArc(
                    center: CGPoint(x: rect.midX, y: rect.midY),
                    radius: rect.width / 2,
                    startAngle: .degrees(-135 + turn(time, 800)),
                    endAngle: .degrees(-45 + turn(time, 800)),
                    clockwise: false
                )
                context.stroke(arc, with: .color(HydraColors.muted), lineWidth: stroke)
            }
            .frame(width: 15, height: 15)
        }
        .padding(.leading, 13)
        .padding(.trailing, 15)
        .frame(height: 42)
        .background {
            shape.fill(chipSurface).shadow(color: .black.opacity(0.55), radius: 16, y: 12)
        }
        .overlay { shape.strokeBorder(chipBorder, lineWidth: 1) }
    }
}
