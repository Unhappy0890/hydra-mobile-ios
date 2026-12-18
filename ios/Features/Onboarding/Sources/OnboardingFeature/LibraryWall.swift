import QuartzCore
import SwiftUI
import UIKit
import simd
import HydraDesign
import HydraModel
import HydraUI

struct StageFrame: Equatable {
    let width: Double
    let barTop: Double
    let panelTop: Double

    static let stageWidth = 390.0
    static let stageHeight = 432.0
    static let usedHeight = 372.0
    static let maxScale = 1.5
    static let minScale = 0.4

    private var top: Double { barTop + 44 }
    private var available: Double { max(panelTop + 10 - top, 0) }

    var scale: Double { min(max(min(available / Self.usedHeight, width / Self.stageWidth), 0.1), Self.maxScale) }
    var isRoomy: Bool { scale >= Self.minScale }
    var height: Double { min(Self.stageHeight * scale, available) }
    var stageTop: Double { top + (available - height) / 2 }
    var centerY: Double { stageTop + Self.stageHeight / 2 * scale }
}

struct WallCover: Hashable {
    let game: Game
    let large: Bool
}

struct Wall: Equatable {
    static let grid = 8
    static let largeTiles = [(column: 0, row: 0), (column: 5, row: 2), (column: 2, row: 5)]

    let large: [WallCover]
    let covers: [WallCover]
    private let cells: [WallCover?]
    private let covered: [Bool]

    init(games: [Game], classics: [Game]) {
        var pool: [Game] = []
        var rest = classics.makeIterator()
        for (index, game) in games.enumerated() {
            pool.append(game)
            if index % 2 == 1, let classic = rest.next() { pool.append(classic) }
        }
        while let classic = rest.next() { pool.append(classic) }
        let picks = [games.first, classics.first ?? games.element(at: 2), games.element(at: 1)].compactMap { $0 }
        large = picks.count == Self.largeTiles.count ? picks.map { WallCover(game: $0, large: true) } : []
        let small = pool.map { WallCover(game: $0, large: false) }

        var covered = Array(repeating: false, count: Self.grid * Self.grid)
        for tile in Self.largeTiles {
            for row in 0...1 {
                for column in 0...1 { covered[(tile.row + row) * Self.grid + tile.column + column] = true }
            }
        }
        var cells = [WallCover?](repeating: nil, count: Self.grid * Self.grid)
        if !small.isEmpty {
            let stride = small.count % 7 == 0 ? 5 : 7
            for (order, cell) in covered.indices.filter({ !covered[$0] }).enumerated() {
                cells[cell] = small[(2 + order * stride) % small.count]
            }
        }
        self.covered = covered
        self.cells = cells
        covers = large + small
    }

    func isCovered(column: Int, row: Int) -> Bool {
        covered[row * Self.grid + column]
    }

    func cover(column: Int, row: Int) -> WallCover? {
        cells[row * Self.grid + column]
    }

    static func == (lhs: Wall, rhs: Wall) -> Bool {
        lhs.covers == rhs.covers
    }
}

struct WallTile: Equatable {
    let cover: WallCover?
    let rect: CGRect
}

enum WallGeometry {
    static let tileWidth = 92.0
    static let tileHeight = 138.0
    static let gap = 10.0
    static let radius = 6.0
    static let stepX = tileWidth + gap
    static let stepY = tileHeight + gap
    static let left = -403.0
    static let top = -587.0
    static let scrollMilliseconds = 42_000.0
    static let period = Double(Wall.grid) * stepY
    static let perspective = 1_100.0
    static let tiltX = 22.0
    static let tiltZ = -24.0
    static let widestZoom = 0.82

    static func projection(frame: StageFrame, size: CGSize, zoom: Double) -> simd_double3x3 {
        let rotation = tiltZ * .pi / 180
        let tilt = tiltX * .pi / 180
        let rotate = simd_double3x3(rows: [
            SIMD3(cos(rotation), -sin(rotation), 0),
            SIMD3(sin(rotation), cos(rotation), 0),
            SIMD3(0, 0, 1),
        ])
        let lean = simd_double3x3(rows: [
            SIMD3(1, 0, 0),
            SIMD3(0, cos(tilt), 0),
            SIMD3(0, -sin(tilt) / perspective, 1),
        ])
        let unit = frame.scale
        let place = simd_double3x3(rows: [
            SIMD3(unit, 0, size.width / 2),
            SIMD3(0, unit, frame.centerY),
            SIMD3(0, 0, 1),
        ])
        let zoom = simd_double3x3(diagonal: SIMD3(zoom, zoom, 1))
        return place * lean * rotate * zoom
    }

    static func lean(frame: StageFrame) -> CATransform3D {
        let tilt = tiltX * .pi / 180
        let rotation = tiltZ * .pi / 180
        var transform = CATransform3DMakeRotation(rotation, 0, 0, 1)
        var lean = CATransform3DIdentity
        lean.m22 = cos(tilt)
        lean.m24 = -sin(tilt) / perspective
        transform = CATransform3DConcat(transform, lean)
        return CATransform3DConcat(transform, CATransform3DMakeScale(frame.scale, frame.scale, 1))
    }

    static func tiles(wall: Wall, frame: StageFrame, size: CGSize) -> [WallTile] {
        let inverse = projection(frame: frame, size: size, zoom: widestZoom).inverse
        let bottom = frame.panelTop + (size.height - frame.panelTop) * 0.1
        let corners = [CGPoint(x: 0, y: 0), CGPoint(x: size.width, y: 0), CGPoint(x: 0, y: bottom), CGPoint(x: size.width, y: bottom)]
            .map { point -> SIMD2<Double> in
                let mapped = inverse * SIMD3(point.x, point.y, 1)
                return SIMD2(mapped.x / mapped.z, mapped.y / mapped.z)
            }
        guard let minX = corners.map(\.x).min(), let maxX = corners.map(\.x).max(),
              let minY = corners.map(\.y).min(), let maxY = corners.map(\.y).max()
        else { return [] }
        let columns = Int(floor((minX - left) / stepX)) - 1...Int(floor((maxX - left) / stepX))
        let rows = Int(floor((minY - top) / stepY)) - 2...Int(floor((maxY + period - top) / stepY))

        var tiles: [WallTile] = []
        for row in rows {
            for column in columns {
                let x = mod(column, Wall.grid)
                let y = mod(row, Wall.grid)
                guard !wall.isCovered(column: x, row: y) else { continue }
                tiles.append(WallTile(cover: wall.cover(column: x, row: y), rect: rect(column: column, row: row, span: 1)))
            }
        }
        for (index, tile) in Wall.largeTiles.enumerated() {
            for row in rows where mod(row, Wall.grid) == tile.row {
                for column in columns where mod(column, Wall.grid) == tile.column {
                    tiles.append(WallTile(cover: wall.large.element(at: index), rect: rect(column: column, row: row, span: 2)))
                }
            }
        }
        return tiles
    }

    static func scroll(at time: Double) -> Double {
        let fraction = (time / scrollMilliseconds).truncatingRemainder(dividingBy: 1)
        return -fraction * period
    }

    private static func rect(column: Int, row: Int, span: Int) -> CGRect {
        CGRect(
            x: left + Double(column) * stepX,
            y: top + Double(row) * stepY,
            width: Double(span) * stepX - gap,
            height: Double(span) * stepY - gap
        )
    }

    private static func mod(_ value: Int, _ divisor: Int) -> Int {
        let remainder = value % divisor
        return remainder < 0 ? remainder + divisor : remainder
    }
}

extension Array {
    func element(at index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

struct LibraryWall: View {
    let games: [Game]
    let classics: [Game]
    let step: Int
    let frame: StageFrame
    let clock: StageClock
    let scrolling: Bool
    let animated: Bool
    @State private var startTime: Double?

    private var zoom: Double {
        switch step {
        case 0: 0.82
        case 1: 1
        default: 1.25
        }
    }

    var body: some View {
        if frame.isRoomy {
            GeometryReader { proxy in
                ZStack(alignment: .top) {
                    if let startTime {
                        WallLayers(
                            wall: Wall(games: games, classics: classics),
                            frame: frame,
                            size: proxy.size,
                            zoom: zoom,
                            startTime: startTime,
                            scrolling: scrolling,
                            animated: animated
                        )
                    }
                    WallShade(frame: frame, height: proxy.size.height)
                }
            }
            .opacity(step == 1 ? 1 : 0)
            .animation(.standard(900), value: step)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { startTime = clock.time }
        }
    }
}

private struct WallShade: View {
    let frame: StageFrame
    let height: Double

    var body: some View {
        let background = HydraColors.surfaceLowest
        let topFade = frame.barTop + 118
        let fadeStart = frame.panelTop - 118
        ZStack(alignment: .top) {
            background.opacity(0.22)
            LinearGradient(
                stops: [
                    .init(color: background, location: 0),
                    .init(color: background.opacity(0.85), location: (frame.barTop + 18) / topFade),
                    .init(color: background.opacity(0), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: topFade)
            LinearGradient(
                stops: [
                    .init(color: background.opacity(0), location: 0),
                    .init(color: background.opacity(0.8), location: 80.0 / 136.0),
                    .init(color: background, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 136)
            .offset(y: fadeStart)
            background
                .frame(height: max(height - frame.panelTop - 18, 0))
                .offset(y: frame.panelTop + 18)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct WallLayers: UIViewRepresentable {
    let wall: Wall
    let frame: StageFrame
    let size: CGSize
    let zoom: Double
    let startTime: Double
    let scrolling: Bool
    let animated: Bool

    func makeUIView(context: Context) -> WallView {
        WallView()
    }

    func updateUIView(_ view: WallView, context: Context) {
        view.update(
            wall: wall,
            frame: frame,
            size: size,
            zoom: zoom,
            startTime: startTime,
            scrolling: scrolling,
            animated: animated,
            displayScale: context.environment.displayScale
        )
    }

    static func dismantleUIView(_ view: WallView, coordinator: ()) {
        view.stop()
    }
}

final class WallView: UIView {
    private let lean = CALayer()
    private let zoomer = CALayer()
    private let scroller = CALayer()
    private var wall: Wall?
    private var frameUsed: StageFrame?
    private var sizeUsed: CGSize?
    private var zoom: Double?
    private var images: [WallCover: CGImage] = [:]
    private var artLayers: [WallCover: [CALayer]] = [:]
    private var loading: [Task<Void, Never>] = []
    private var requested: Set<WallCover> = []
    private var loadingUnit: Double?
    private static let scrollKey = "scroll"
    private static let rescaleThreshold = 0.1
    private static let resizeSettleMilliseconds = 200
    private static let reveal = CAMediaTimingFunction(controlPoints: 0.25, 0.1, 0.25, 1)
    private static let stage = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        clipsToBounds = true
        layer.addSublayer(lean)
        lean.addSublayer(zoomer)
        zoomer.addSublayer(scroller)
        for layer in [lean, zoomer, scroller] {
            layer.bounds = .zero
            layer.actions = ["position": NSNull(), "transform": NSNull(), "sublayers": NSNull()]
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    func update(
        wall: Wall,
        frame: StageFrame,
        size: CGSize,
        zoom: Double,
        startTime: Double,
        scrolling: Bool,
        animated: Bool,
        displayScale: Double
    ) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if wall != self.wall || frame != frameUsed || size != sizeUsed {
            self.wall = wall
            frameUsed = frame
            sizeUsed = size
            lean.position = CGPoint(x: size.width / 2, y: frame.centerY)
            lean.transform = WallGeometry.lean(frame: frame)
            layout(WallGeometry.tiles(wall: wall, frame: frame, size: size))
            load(wall.covers, unit: frame.scale, displayScale: displayScale)
        }
        if scrolling {
            if scroller.animation(forKey: Self.scrollKey) == nil {
                let scroll = CABasicAnimation(keyPath: "position.y")
                scroll.fromValue = 0
                scroll.toValue = -WallGeometry.period
                scroll.duration = WallGeometry.scrollMilliseconds / 1_000
                scroll.repeatCount = .infinity
                scroll.timeOffset = (startTime / 1_000).truncatingRemainder(dividingBy: scroll.duration)
                scroll.isRemovedOnCompletion = false
                scroller.add(scroll, forKey: Self.scrollKey)
            }
        } else {
            scroller.removeAnimation(forKey: Self.scrollKey)
            scroller.position = CGPoint(x: 0, y: WallGeometry.scroll(at: startTime))
        }
        CATransaction.commit()

        guard zoom != self.zoom else { return }
        let first = self.zoom == nil
        self.zoom = zoom
        let target = CATransform3DMakeScale(zoom, zoom, 1)
        if first || !animated {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            zoomer.transform = target
            CATransaction.commit()
            return
        }
        let change = CABasicAnimation(keyPath: "transform")
        change.fromValue = zoomer.presentation()?.transform ?? zoomer.transform
        change.toValue = target
        change.duration = 1.3
        change.timingFunction = Self.stage
        zoomer.add(change, forKey: "zoom")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        zoomer.transform = target
        CATransaction.commit()
    }

    func stop() {
        loading.forEach { $0.cancel() }
    }

    private func layout(_ tiles: [WallTile]) {
        scroller.sublayers?.forEach { $0.removeFromSuperlayer() }
        artLayers = [:]
        let surface = HydraColors.surfaceLow.resolve(in: EnvironmentValues()).cgColor
        for tile in tiles {
            let plate = CALayer()
            plate.frame = tile.rect
            plate.cornerRadius = WallGeometry.radius
            plate.backgroundColor = surface
            scroller.addSublayer(plate)
            guard let cover = tile.cover else { continue }
            let art = CALayer()
            art.frame = tile.rect
            art.contentsGravity = .resize
            art.actions = ["contents": NSNull(), "opacity": NSNull()]
            if let image = images[cover] {
                art.contents = image
                plate.isHidden = true
            } else {
                art.opacity = 0
            }
            scroller.addSublayer(art)
            artLayers[cover, default: []].append(art)
        }
    }

    private func load(_ covers: [WallCover], unit: Double, displayScale: Double) {
        let rescaled = loadingUnit.map { abs($0 - unit) / $0 >= Self.rescaleThreshold } ?? false
        if rescaled {
            loading.forEach { $0.cancel() }
            loading = []
            requested = []
        }
        if loadingUnit == nil || rescaled { loadingUnit = unit }
        let pending = Set(covers).subtracting(requested)
        guard !pending.isEmpty else { return }
        requested.formUnion(pending)
        loading.append(Task { [weak self] in
            if rescaled { try? await Task.sleep(for: .milliseconds(Self.resizeSettleMilliseconds)) }
            await withTaskGroup(of: (WallCover, CGImage?).self) { group in
                for cover in pending {
                    group.addTask { (cover, await WallArt.tile(for: cover, unit: unit, displayScale: displayScale)) }
                }
                for await (cover, image) in group {
                    guard !Task.isCancelled, let image else { continue }
                    self?.show(image, for: cover)
                }
            }
        })
    }

    private func show(_ image: CGImage, for cover: WallCover) {
        images[cover] = image
        for art in artLayers[cover] ?? [] {
            let shown = art.contents != nil
            art.contents = image
            guard !shown else { continue }
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = 0.5
            fade.timingFunction = Self.reveal
            art.add(fade, forKey: "reveal")
            art.opacity = 1
        }
    }
}

enum WallArt {
    static let classicBlurCell = 18.0
    static let classicBackdropScale = 1.24
    static let classicBackdropBrightness = 0.55
    static let classicArtWidth = 0.7
    static let classicArtHeight = 0.76

    static func tile(for cover: WallCover, unit: Double, displayScale: Double) async -> CGImage? {
        let span = cover.large ? 2.0 : 1.0
        let size = CGSize(
            width: (span * WallGeometry.stepX - WallGeometry.gap) * unit,
            height: (span * WallGeometry.stepY - WallGeometry.gap) * unit
        )
        let classic = cover.game.shop == LibraryGame.classicsShop
        let urls = classic ? [cover.game.coverUrl] : steamCoverUrls(cover.game.coverUrl, preferSmall: !cover.large)
        for url in urls {
            guard let request = RemoteImageRequest(url),
                  let source = try? await RemoteImageLoader.shared.image(for: request)
            else { continue }
            if Task.isCancelled { return nil }
            return render(source, size: size, unit: unit, classic: classic, displayScale: displayScale)
        }
        return nil
    }

    private static func render(_ source: UIImage, size: CGSize, unit: Double, classic: Bool, displayScale: Double) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = displayScale
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            let bounds = CGRect(origin: .zero, size: size)
            UIBezierPath(roundedRect: bounds, cornerRadius: WallGeometry.radius * unit).addClip()
            if classic {
                drawClassic(source, in: bounds, unit: unit, context: context.cgContext)
            } else {
                source.draw(in: fill(source.size, into: bounds))
            }
        }
        return image.cgImage
    }

    private static func drawClassic(_ source: UIImage, in bounds: CGRect, unit: Double, context: CGContext) {
        let backdrop = bounds.insetBy(
            dx: -bounds.width * (classicBackdropScale - 1) / 2,
            dy: -bounds.height * (classicBackdropScale - 1) / 2
        )
        let cell = max((bounds.width / unit / classicBlurCell).rounded(), 1)
        let tinySize = CGSize(width: cell, height: max((cell * source.size.height / max(source.size.width, 1)).rounded(), 1))
        let tinyFormat = UIGraphicsImageRendererFormat()
        tinyFormat.scale = 1
        let tiny = UIGraphicsImageRenderer(size: tinySize, format: tinyFormat).image { _ in
            source.draw(in: CGRect(origin: .zero, size: tinySize))
        }
        context.interpolationQuality = .high
        tiny.draw(in: fill(tiny.size, into: backdrop))
        context.setFillColor(UIColor.black.withAlphaComponent(1 - classicBackdropBrightness).cgColor)
        context.fill(bounds)

        let fit = min(bounds.width * classicArtWidth / source.size.width, bounds.height * classicArtHeight / source.size.height)
        let art = CGRect(
            x: (bounds.width - source.size.width * fit) / 2,
            y: (bounds.height - source.size.height * fit) / 2,
            width: source.size.width * fit,
            height: source.size.height * fit
        )
        let corner = UIBezierPath(roundedRect: art, cornerRadius: 2 * unit)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: 8 * unit), blur: 10 * unit, color: UIColor.black.withAlphaComponent(0.6).cgColor)
        UIColor.black.setFill()
        corner.fill()
        context.restoreGState()
        corner.addClip()
        source.draw(in: art)
    }

    private static func fill(_ image: CGSize, into bounds: CGRect) -> CGRect {
        let scale = max(bounds.width / max(image.width, 1), bounds.height / max(image.height, 1))
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }
}
