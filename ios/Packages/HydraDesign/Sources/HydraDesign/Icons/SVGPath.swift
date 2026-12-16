import CoreGraphics
import SwiftUI

/// One drawing step of a parsed SVG path, in absolute coordinates. Arcs come out as cubic Bézier
/// segments, `H`/`V` as lines and `S`/`T` with their reflected control points spelled out, so a
/// path is just moves, lines, curves and closes.
public enum SVGPathCommand: Equatable, Sendable {
    case move(to: CGPoint)
    case line(to: CGPoint)
    case quadCurve(to: CGPoint, control: CGPoint)
    case curve(to: CGPoint, control1: CGPoint, control2: CGPoint)
    case close
}

public enum SVGPathError: Error, Equatable, Sendable {
    /// A character that is neither a command, a number nor a separator.
    case unexpectedCharacter(Character, offset: Int)
    /// A command whose arguments ran out early.
    case missingArgument(command: Character, offset: Int)
    /// Numbers before the first command, or after a close.
    case missingCommand(offset: Int)
}

/// A small SVG path-data parser (`d="…"`) for Hydra's brand glyphs: the Hydra mark, Steam and Epic.
/// Supports every command of the SVG 1.1 grammar (M L H V C S Q T A Z, absolute and relative),
/// implicit repeats, compact numbers (`1.65-.33`, `.5.5`, `1e-3`) and packed arc flags (`a1 1 0 011 1`).
public enum SVGPath {
    /// Parses `data` into absolute drawing commands.
    public static func commands(_ data: String) throws -> [SVGPathCommand] {
        var parser = Parser(Array(data.utf8))
        return try parser.parse()
    }

    /// Parses `data` into a SwiftUI path in the SVG's own coordinates.
    public static func path(_ data: String) throws -> Path {
        path(from: try commands(data))
    }

    public static func path(from commands: [SVGPathCommand]) -> Path {
        var path = Path()
        for command in commands {
            switch command {
            case let .move(point): path.move(to: point)
            case let .line(point): path.addLine(to: point)
            case let .quadCurve(point, control): path.addQuadCurve(to: point, control: control)
            case let .curve(point, control1, control2): path.addCurve(to: point, control1: control1, control2: control2)
            case .close: path.closeSubpath()
            }
        }
        return path
    }
}

// MARK: - Parser

private struct Parser {
    private let bytes: [UInt8]
    private var index = 0
    private var commands: [SVGPathCommand] = []
    private var current = CGPoint.zero
    private var subpathStart = CGPoint.zero
    /// Second control point of the previous C/S, for S's reflection.
    private var lastCubicControl: CGPoint?
    /// Control point of the previous Q/T, for T's reflection.
    private var lastQuadControl: CGPoint?

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    mutating func parse() throws -> [SVGPathCommand] {
        var command: UInt8?
        while true {
            skipSeparators()
            guard index < bytes.count else { break }
            let byte = bytes[index]
            if isCommand(byte) {
                command = byte
                index += 1
            } else if !startsNumber(byte) {
                throw SVGPathError.unexpectedCharacter(Character(UnicodeScalar(byte)), offset: index)
            }
            guard let active = command else { throw SVGPathError.missingCommand(offset: index) }
            try apply(active)
            // Arguments after a moveto are implicit linetos.
            if active == UInt8(ascii: "M") { command = UInt8(ascii: "L") }
            if active == UInt8(ascii: "m") { command = UInt8(ascii: "l") }
            if active == UInt8(ascii: "Z") || active == UInt8(ascii: "z") { command = nil }
        }
        return commands
    }

    private mutating func apply(_ command: UInt8) throws {
        let relative = command >= UInt8(ascii: "a")
        let origin = relative ? current : .zero
        let name = Character(UnicodeScalar(command))
        switch command | 0x20 { // lowercased
        case UInt8(ascii: "m"):
            let point = try point(name, from: origin)
            commands.append(.move(to: point))
            current = point
            subpathStart = point
            resetControls()
        case UInt8(ascii: "l"):
            let point = try point(name, from: origin)
            line(to: point)
        case UInt8(ascii: "h"):
            let x = try number(name)
            line(to: CGPoint(x: relative ? current.x + x : x, y: current.y))
        case UInt8(ascii: "v"):
            let y = try number(name)
            line(to: CGPoint(x: current.x, y: relative ? current.y + y : y))
        case UInt8(ascii: "c"):
            let control1 = try point(name, from: origin)
            let control2 = try point(name, from: origin)
            let end = try point(name, from: origin)
            curve(to: end, control1: control1, control2: control2)
        case UInt8(ascii: "s"):
            let control2 = try point(name, from: origin)
            let end = try point(name, from: origin)
            let control1 = lastCubicControl.map { reflect($0, around: current) } ?? current
            curve(to: end, control1: control1, control2: control2)
        case UInt8(ascii: "q"):
            let control = try point(name, from: origin)
            let end = try point(name, from: origin)
            quadCurve(to: end, control: control)
        case UInt8(ascii: "t"):
            let end = try point(name, from: origin)
            let control = lastQuadControl.map { reflect($0, around: current) } ?? current
            quadCurve(to: end, control: control)
        case UInt8(ascii: "a"):
            let radiusX = try number(name)
            let radiusY = try number(name)
            let rotation = try number(name)
            let largeArc = try flag(name)
            let sweep = try flag(name)
            let end = try point(name, from: origin)
            arc(to: end, radiusX: radiusX, radiusY: radiusY, rotation: rotation, largeArc: largeArc, sweep: sweep)
        case UInt8(ascii: "z"):
            commands.append(.close)
            current = subpathStart
            resetControls()
        default:
            throw SVGPathError.unexpectedCharacter(name, offset: index - 1)
        }
    }

    // MARK: Drawing

    private mutating func line(to point: CGPoint) {
        commands.append(.line(to: point))
        current = point
        resetControls()
    }

    private mutating func curve(to point: CGPoint, control1: CGPoint, control2: CGPoint) {
        commands.append(.curve(to: point, control1: control1, control2: control2))
        current = point
        lastCubicControl = control2
        lastQuadControl = nil
    }

    private mutating func quadCurve(to point: CGPoint, control: CGPoint) {
        commands.append(.quadCurve(to: point, control: control))
        current = point
        lastQuadControl = control
        lastCubicControl = nil
    }

    private mutating func arc(to end: CGPoint, radiusX: Double, radiusY: Double, rotation: Double, largeArc: Bool, sweep: Bool) {
        let segments = ArcConversion.cubics(
            from: current, to: end, radiusX: radiusX, radiusY: radiusY,
            rotationDegrees: rotation, largeArc: largeArc, sweep: sweep
        )
        if segments.isEmpty {
            // Zero radii draw a straight line; a zero-length arc draws nothing.
            if current != end { line(to: end) }
            return
        }
        for segment in segments {
            commands.append(.curve(to: segment.end, control1: segment.control1, control2: segment.control2))
        }
        current = end
        resetControls()
    }

    private mutating func resetControls() {
        lastCubicControl = nil
        lastQuadControl = nil
    }

    private func reflect(_ point: CGPoint, around center: CGPoint) -> CGPoint {
        CGPoint(x: 2 * center.x - point.x, y: 2 * center.y - point.y)
    }

    // MARK: Tokens

    private mutating func point(_ command: Character, from origin: CGPoint) throws -> CGPoint {
        let x = try number(command)
        let y = try number(command)
        return CGPoint(x: origin.x + x, y: origin.y + y)
    }

    private mutating func number(_ command: Character) throws -> Double {
        skipSeparators()
        let start = index
        if index < bytes.count, bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-") { index += 1 }
        var digits = 0
        while index < bytes.count, isDigit(bytes[index]) { index += 1; digits += 1 }
        if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
            index += 1
            while index < bytes.count, isDigit(bytes[index]) { index += 1; digits += 1 }
        }
        guard digits > 0 else {
            index = start
            throw SVGPathError.missingArgument(command: command, offset: start)
        }
        if index < bytes.count, bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E") {
            var lookahead = index + 1
            if lookahead < bytes.count, bytes[lookahead] == UInt8(ascii: "+") || bytes[lookahead] == UInt8(ascii: "-") { lookahead += 1 }
            if lookahead < bytes.count, isDigit(bytes[lookahead]) {
                index = lookahead
                while index < bytes.count, isDigit(bytes[index]) { index += 1 }
            }
        }
        let text = String(decoding: bytes[start..<index], as: UTF8.self)
        guard let value = Double(text) else { throw SVGPathError.missingArgument(command: command, offset: start) }
        return value
    }

    /// Arc flags are a single 0 or 1 and may touch the next number ("011 1").
    private mutating func flag(_ command: Character) throws -> Bool {
        skipSeparators()
        guard index < bytes.count else { throw SVGPathError.missingArgument(command: command, offset: index) }
        switch bytes[index] {
        case UInt8(ascii: "0"): index += 1; return false
        case UInt8(ascii: "1"): index += 1; return true
        default: throw SVGPathError.missingArgument(command: command, offset: index)
        }
    }

    private mutating func skipSeparators() {
        while index < bytes.count {
            switch bytes[index] {
            case UInt8(ascii: " "), UInt8(ascii: ","), UInt8(ascii: "\n"), UInt8(ascii: "\t"), UInt8(ascii: "\r"): index += 1
            default: return
            }
        }
    }

    private func isDigit(_ byte: UInt8) -> Bool { byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9") }

    private func startsNumber(_ byte: UInt8) -> Bool {
        isDigit(byte) || byte == UInt8(ascii: "-") || byte == UInt8(ascii: "+") || byte == UInt8(ascii: ".")
    }

    private func isCommand(_ byte: UInt8) -> Bool {
        switch byte | 0x20 {
        case UInt8(ascii: "m"), UInt8(ascii: "l"), UInt8(ascii: "h"), UInt8(ascii: "v"), UInt8(ascii: "c"),
             UInt8(ascii: "s"), UInt8(ascii: "q"), UInt8(ascii: "t"), UInt8(ascii: "a"), UInt8(ascii: "z"):
            return true
        default:
            return false
        }
    }
}

// MARK: - Arcs

/// SVG elliptical arcs (endpoint parameterization) as cubic Béziers, per SVG 1.1 appendix F.6.
enum ArcConversion {
    struct Segment: Equatable {
        var control1: CGPoint
        var control2: CGPoint
        var end: CGPoint
    }

    /// Empty when the arc degenerates: same endpoints (draw nothing) or a zero radius (draw a line).
    static func cubics(
        from start: CGPoint,
        to end: CGPoint,
        radiusX: Double,
        radiusY: Double,
        rotationDegrees: Double,
        largeArc: Bool,
        sweep: Bool
    ) -> [Segment] {
        if start == end { return [] }
        var rx = abs(radiusX)
        var ry = abs(radiusY)
        if rx == 0 || ry == 0 { return [] }

        let phi = rotationDegrees * .pi / 180
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)
        let dx = (start.x - end.x) / 2
        let dy = (start.y - end.y) / 2
        let x1 = cosPhi * dx + sinPhi * dy
        let y1 = -sinPhi * dx + cosPhi * dy

        // Radii too small to reach: scale them up just enough.
        let lambda = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lambda > 1 {
            rx *= lambda.squareRoot()
            ry *= lambda.squareRoot()
        }

        let numerator = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let denominator = rx * rx * y1 * y1 + ry * ry * x1 * x1
        let coefficient = (largeArc != sweep ? 1.0 : -1.0) * max(0, numerator / denominator).squareRoot()
        let centerX1 = coefficient * rx * y1 / ry
        let centerY1 = coefficient * -ry * x1 / rx
        let centerX = cosPhi * centerX1 - sinPhi * centerY1 + (start.x + end.x) / 2
        let centerY = sinPhi * centerX1 + cosPhi * centerY1 + (start.y + end.y) / 2

        let startVector = CGPoint(x: (x1 - centerX1) / rx, y: (y1 - centerY1) / ry)
        let endVector = CGPoint(x: (-x1 - centerX1) / rx, y: (-y1 - centerY1) / ry)
        let theta = angle(from: CGPoint(x: 1, y: 0), to: startVector)
        var delta = angle(from: startVector, to: endVector)
        if !sweep, delta > 0 { delta -= 2 * .pi }
        if sweep, delta < 0 { delta += 2 * .pi }

        let count = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / Double(count)
        let handle = 4.0 / 3.0 * tan(step / 4)

        func map(_ unit: CGPoint) -> CGPoint {
            CGPoint(
                x: centerX + rx * cosPhi * unit.x - ry * sinPhi * unit.y,
                y: centerY + rx * sinPhi * unit.x + ry * cosPhi * unit.y
            )
        }

        var segments: [Segment] = []
        segments.reserveCapacity(count)
        for i in 0..<count {
            let a1 = theta + Double(i) * step
            let a2 = a1 + step
            let p1 = CGPoint(x: cos(a1), y: sin(a1))
            let p2 = CGPoint(x: cos(a2), y: sin(a2))
            let c1 = CGPoint(x: p1.x - handle * p1.y, y: p1.y + handle * p1.x)
            let c2 = CGPoint(x: p2.x + handle * p2.y, y: p2.y - handle * p2.x)
            segments.append(Segment(control1: map(c1), control2: map(c2), end: i == count - 1 ? end : map(p2)))
        }
        return segments
    }

    private static func angle(from u: CGPoint, to v: CGPoint) -> Double {
        atan2(u.x * v.y - u.y * v.x, u.x * v.x + u.y * v.y)
    }
}
