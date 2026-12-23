import CoreGraphics
import SwiftUI
import Testing
@testable import HydraDesign

@Suite struct SVGPathTests {
    private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    @Test func movesAndLinesAbsoluteAndRelative() throws {
        let commands = try SVGPath.commands("M1 2 L3 4 l1 1 m2 0 l0 -2")
        #expect(commands == [.move(to: p(1, 2)), .line(to: p(3, 4)), .line(to: p(4, 5)), .move(to: p(6, 5)), .line(to: p(6, 3))])
    }

    @Test func argumentsAfterAMoveAreImplicitLines() throws {
        #expect(try SVGPath.commands("M0 0 10 0 10 10") == [.move(to: p(0, 0)), .line(to: p(10, 0)), .line(to: p(10, 10))])
        #expect(try SVGPath.commands("m1 1 2 2") == [.move(to: p(1, 1)), .line(to: p(3, 3))])
    }

    @Test func horizontalAndVerticalLines() throws {
        #expect(try SVGPath.commands("M1 1H5V7h-2v-1") == [.move(to: p(1, 1)), .line(to: p(5, 1)), .line(to: p(5, 7)), .line(to: p(3, 7)), .line(to: p(3, 6))])
    }

    @Test func compactNumbers() throws {
        // Signs and second decimal points start new numbers; exponents belong to the number.
        #expect(try SVGPath.commands("M1.5-2.5.5.5") == [.move(to: p(1.5, -2.5)), .line(to: p(0.5, 0.5))])
        #expect(try SVGPath.commands("M1e1,2E-1") == [.move(to: p(10, 0.2))])
        #expect(try SVGPath.commands("M-.5+.25") == [.move(to: p(-0.5, 0.25))])
    }

    @Test func smoothCubicReflectsThePreviousControlPoint() throws {
        let commands = try SVGPath.commands("M0 0C1 1 2 1 3 0S5 -1 6 0")
        #expect(commands.last == .curve(to: p(6, 0), control1: p(4, -1), control2: p(5, -1)))
    }

    @Test func smoothCubicWithoutAPreviousCurveStartsAtTheCurrentPoint() throws {
        let commands = try SVGPath.commands("M0 0L2 0s1 1 2 0")
        #expect(commands.last == .curve(to: p(4, 0), control1: p(2, 0), control2: p(3, 1)))
    }

    @Test func relativeCubics() throws {
        #expect(try SVGPath.commands("M10 10c1 1 2 1 3 0") == [.move(to: p(10, 10)), .curve(to: p(13, 10), control1: p(11, 11), control2: p(12, 11))])
    }

    @Test func quadraticAndSmoothQuadratic() throws {
        let commands = try SVGPath.commands("M0 0Q1 1 2 0T4 0q1 1 2 0")
        #expect(commands == [
            .move(to: p(0, 0)),
            .quadCurve(to: p(2, 0), control: p(1, 1)),
            .quadCurve(to: p(4, 0), control: p(3, -1)),
            .quadCurve(to: p(6, 0), control: p(5, 1)),
        ])
    }

    @Test func closeReturnsToTheSubpathStart() throws {
        let commands = try SVGPath.commands("M1 1L2 2Zl1 0z")
        #expect(commands == [.move(to: p(1, 1)), .line(to: p(2, 2)), .close, .line(to: p(2, 1)), .close])
    }

    @Test func arcsBecomeCubicsThatEndExactly() throws {
        let commands = try SVGPath.commands("M0 0A5 5 0 0 1 10 0")
        let curves = commands.dropFirst()
        #expect(curves.count == 2) // a half circle, in ≤ 90° pieces
        guard case let .curve(end, _, _)? = curves.last else {
            Issue.record("expected a curve")
            return
        }
        #expect(end == p(10, 0))
    }

    @Test func circleHelperFromAndroidDrawsTheCircle() throws {
        // HydraIcons.circle(12, 12, 9): two half arcs.
        let path = try SVGPath.path("M3,12 a9,9 0 1,0 18,0 a9,9 0 1,0 -18,0")
        let bounds = path.cgPath.boundingBoxOfPath
        #expect(abs(bounds.minX - 3) < 0.01)
        #expect(abs(bounds.maxX - 21) < 0.01)
        #expect(abs(bounds.minY - 3) < 0.05)
        #expect(abs(bounds.maxY - 21) < 0.05)
    }

    @Test func sweepFlagPicksTheSide() throws {
        let clockwise = try SVGPath.path("M0 0A5 5 0 0 1 10 0").cgPath.boundingBoxOfPath
        let counter = try SVGPath.path("M0 0A5 5 0 0 0 10 0").cgPath.boundingBoxOfPath
        // y grows downwards: sweep 1 bulges up (negative y), sweep 0 down.
        #expect(clockwise.minY < -4.9)
        #expect(counter.maxY > 4.9)
    }

    @Test func packedArcFlags() throws {
        let commands = try SVGPath.commands("M0 0a1 1 0 011 1")
        guard case let .curve(end, _, _)? = commands.last else {
            Issue.record("expected a curve")
            return
        }
        #expect(abs(end.x - 1) < 1e-9 && abs(end.y - 1) < 1e-9)
    }

    @Test func tooSmallRadiiScaleUp() throws {
        // Radius 1 can't span 10 units; the arc becomes the half circle of radius 5.
        let bounds = try SVGPath.path("M0 0A1 1 0 0 1 10 0").cgPath.boundingBoxOfPath
        #expect(abs(bounds.minY + 5) < 0.05)
    }

    @Test func degenerateArcs() throws {
        #expect(try SVGPath.commands("M0 0A0 5 0 0 1 10 0") == [.move(to: p(0, 0)), .line(to: p(10, 0))])
        #expect(try SVGPath.commands("M1 1A5 5 0 0 1 1 1") == [.move(to: p(1, 1))])
    }

    @Test func errors() {
        #expect(throws: SVGPathError.missingCommand(offset: 0)) { try SVGPath.commands("1 2") }
        #expect(throws: SVGPathError.missingArgument(command: "M", offset: 2)) { try SVGPath.commands("M1") }
        #expect(throws: SVGPathError.unexpectedCharacter("X", offset: 5)) { try SVGPath.commands("M1 2 X") }
        #expect(throws: SVGPathError.missingCommand(offset: 7)) { try SVGPath.commands("M0 0 Z 1 2") }
    }

    @Test func emptyDataIsAnEmptyPath() throws {
        #expect(try SVGPath.commands("").isEmpty)
        #expect(try SVGPath.commands("  \n").isEmpty)
    }

    // MARK: Hydra's glyphs

    @Test func everyBrandGlyphParses() throws {
        for data in [HydraIconPaths.logo, HydraIconPaths.steam, HydraIconPaths.epicShield, HydraIconPaths.epicLogo] {
            #expect(try !SVGPath.commands(data).isEmpty)
        }
    }

    @Test func pathDataSurvivedTheMultilineLiterals() {
        // Same lengths as the Kotlin constants: no newline or lost space where the literals wrap.
        #expect(HydraIconPaths.logo.count == 3044)
        #expect(HydraIconPaths.creature.count == 12366)
        #expect(HydraIconPaths.steam.count == 707)
        #expect(HydraIconPaths.epicShield.count == 957)
        #expect(HydraIconPaths.epicLogo.count == 9980)
        #expect(!HydraIconPaths.logo.contains("\n"))
        #expect(!HydraIconPaths.epicLogo.contains("\n"))
    }

    @Test func logoHasElevenSubpathsForTheSplash() throws {
        #expect(HydraIconPaths.logoParts.count == 11)
        #expect(HydraLogoShape.partCount == 11)
        for part in HydraIconPaths.logoParts {
            #expect(part.hasPrefix("M"))
            let moves = try SVGPath.commands(part).filter { if case .move = $0 { true } else { false } }
            #expect(moves.count == 1)
        }
    }

    @Test func glyphsStayInsideTheirViewports() throws {
        let cases: [(String, CGSize)] = [
            (HydraIconPaths.logo, HydraLogoShape.viewport),
            (HydraIconPaths.steam, SteamLogoShape.viewport),
            (HydraIconPaths.epicShield, EpicShieldShape.viewport),
            (HydraIconPaths.epicLogo, EpicLogoShape.viewport),
        ]
        for (data, viewport) in cases {
            let bounds = try SVGPath.path(data).cgPath.boundingBoxOfPath
            #expect(bounds.minX >= -0.01 && bounds.minY >= -0.01)
            #expect(bounds.maxX <= viewport.width + 0.01 && bounds.maxY <= viewport.height + 0.01)
            // And they fill most of it.
            #expect(bounds.width > viewport.width * 0.6 || bounds.height > viewport.height * 0.6)
        }
    }

    @Test func creatureFillsItsViewportLikeAndroidsEvenOddFill() throws {
        let viewport = CGRect(origin: .zero, size: HydraCreatureShape.viewport)
        let creature = HydraCreatureShape().path(in: viewport)
        let bounds = creature.cgPath.boundingBoxOfPath
        #expect(viewport.insetBy(dx: -0.01, dy: -0.01).contains(bounds))
        #expect(bounds.width > viewport.width * 0.95 && bounds.height > viewport.height * 0.95)

        let offset = HydraCreatureShape.drawingOffset
        let drawing = try SVGPath.path(HydraIconPaths.creature).offsetBy(dx: offset.x, dy: offset.y)
        let points = stride(from: 0.5, to: viewport.height, by: 3).flatMap { y in
            stride(from: 0.5, to: viewport.width, by: 3).map { x in CGPoint(x: x, y: y) }
        }
        #expect(points.filter { creature.contains($0) != drawing.contains($0, eoFill: true) }.isEmpty)
    }

    @Test func svgShapeFitsAndCentresTheViewport() {
        let shape = SVGShape(path: Path(CGRect(x: 0, y: 0, width: 20, height: 10)), viewport: CGSize(width: 20, height: 10))
        let bounds = shape.path(in: CGRect(x: 0, y: 0, width: 40, height: 40)).cgPath.boundingBoxOfPath
        #expect(bounds == CGRect(x: 0, y: 10, width: 40, height: 20))
    }
}
