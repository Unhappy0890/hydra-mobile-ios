import SwiftUI
import HydraDesign
import HydraModel

// Android's RecompilationUi.kt: the tested-level medal on recompilation reviews and the game page.

/// A round medal for how well a recompilation was tested: a metal disc, an inset face with the
/// gradient reversed, and a check (or a dash when untested).
public struct TestedMedal: View {
    private let level: TestedLevel
    private let size: CGFloat

    public init(level: TestedLevel, size: CGFloat = 18) {
        self.level = level
        self.size = size
    }

    public var body: some View {
        Canvas { context, canvasSize in
            let d = min(canvasSize.width, canvasSize.height)
            let stops = testedMedalStops(level)
            let outerStart = CGPoint(x: d * 0.2, y: 0)
            let outerEnd = CGPoint(x: d * 0.8, y: d)
            let outer = Path(ellipseIn: CGRect(x: 0, y: 0, width: d, height: d))
            context.fill(outer, with: .linearGradient(Gradient(colors: stops), startPoint: outerStart, endPoint: outerEnd))

            let inner = d / 2 * 0.73
            let face = Path(ellipseIn: CGRect(x: d / 2 - inner, y: d / 2 - inner, width: inner * 2, height: inner * 2))
            context.fill(face, with: .linearGradient(Gradient(colors: stops), startPoint: outerEnd, endPoint: outerStart))
            context.stroke(face, with: .color(Color(hex: 0x000000, opacity: 46.0 / 255)), lineWidth: d * 0.03)

            var mark = Path()
            if level == .untested {
                mark.move(to: CGPoint(x: d * 0.38, y: d * 0.5))
                mark.addLine(to: CGPoint(x: d * 0.62, y: d * 0.5))
            } else {
                mark.move(to: CGPoint(x: d * 0.35, y: d * 0.51))
                mark.addLine(to: CGPoint(x: d * 0.455, y: d * 0.615))
                mark.addLine(to: CGPoint(x: d * 0.65, y: d * 0.41))
            }
            let ink = level == .untested ? Color(hex: 0x8B8C92) : Color(hex: 0x000000, opacity: 184.0 / 255)
            context.stroke(mark, with: .color(ink), style: StrokeStyle(lineWidth: d * 0.085, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(testedLevelLabel(level))
    }
}

/// The medal's metal, light to dark.
func testedMedalStops(_ level: TestedLevel) -> [Color] {
    let hex: [UInt32] = switch level {
    case .platinum: [0xEAF8FF, 0xA9D6E8, 0x5E9DB3]
    case .gold: [0xFFF1C2, 0xF2C94C, 0xB7861F]
    case .silver: [0xF5F5F5, 0xC9CCD1, 0x8A8F98]
    case .bronze: [0xFFD9B8, 0xD98C4A, 0x8A4B1E]
    case .untested: [0x4A4A4C, 0x3A3A3C, 0x2E2E30]
    }
    return hex.map { Color(hex: $0) }
}

/// "Platinum", "Gold", "Silver", "Bronze" or "Untested".
public func testedLevelLabel(_ level: TestedLevel) -> String {
    switch level {
    case .platinum: String(localized: "Platinum", bundle: #bundle)
    case .gold: String(localized: "Gold", bundle: #bundle)
    case .silver: String(localized: "Silver", bundle: #bundle)
    case .bronze: String(localized: "Bronze", bundle: #bundle)
    case .untested: String(localized: "Untested", bundle: #bundle)
    }
}

#Preview("Tested medals") {
    VStack(spacing: 16) {
        HStack(spacing: 12) {
            ForEach(TestedLevel.allCases, id: \.self) { TestedMedal(level: $0, size: 28) }
        }
        HStack(spacing: 12) {
            ForEach(TestedLevel.allCases, id: \.self) { level in
                HStack(spacing: 4) {
                    TestedMedal(level: level, size: 14)
                    Text(testedLevelLabel(level)).font(HydraFont.labelMedium).foregroundStyle(HydraColors.body)
                }
            }
        }
    }
    .hydraUIPreview()
}
