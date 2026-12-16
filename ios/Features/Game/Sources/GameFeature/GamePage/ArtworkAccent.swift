import SwiftUI
import UIKit
import HydraDesign

/// Primary-button colours for the game page.
struct AccentColors: Equatable, Sendable {
    var container: Color
    var content: Color

    static let `default` = AccentColors(container: HydraColors.muted, content: HydraColors.background)
}

/// An sRGB colour as 0…255 channels, the `Int` colours Android's `ColorUtils` works on.
struct RGB: Equatable, Hashable, Sendable {
    var red: Int
    var green: Int
    var blue: Int

    init(_ red: Int, _ green: Int, _ blue: Int) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    init(hex: UInt32) {
        self.init(Int((hex >> 16) & 0xFF), Int((hex >> 8) & 0xFF), Int(hex & 0xFF))
    }

    var color: Color { Color(.sRGB, red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255) }

    static let white = RGB(255, 255, 255)
    /// `HydraColors.background`, the dark label colour.
    static let darkText = RGB(0x15, 0x15, 0x15)
}

/// Android's `normaliseAccent` and the `ColorUtils` maths it uses, to the same rounding.
enum ArtworkAccent {
    static let minContrast = 4.5

    /// Keeps the hue, lifts saturation, clamps lightness to a mid tone, then chooses white or dark
    /// text by WCAG contrast. Darkens step by step if neither passes. Nil for greyish artwork, so
    /// the caller falls back to Hydra white.
    static func normalise(_ rgb: RGB) -> (container: RGB, darkContent: Bool)? {
        var hsl = toHSL(rgb)
        if hsl.saturation < 0.2 { return nil }
        hsl.saturation = max(hsl.saturation, 0.45)
        hsl.lightness = min(max(hsl.lightness, 0.40), 0.55)
        for _ in 0..<8 {
            let color = fromHSL(hsl)
            let onWhite = contrast(RGB.white, color)
            let onDark = contrast(RGB.darkText, color)
            if onWhite >= minContrast && onWhite >= onDark { return (color, false) }
            if onDark >= minContrast { return (color, true) }
            hsl.lightness -= 0.03
        }
        return nil
    }

    static func accentColors(_ rgb: RGB) -> AccentColors? {
        normalise(rgb).map { AccentColors(container: $0.container.color, content: $0.darkContent ? HydraColors.background : .white) }
    }

    struct HSL: Equatable {
        var hue: Float
        var saturation: Float
        var lightness: Float
    }

    /// `ColorUtils.RGBToHSL`.
    static func toHSL(_ rgb: RGB) -> HSL {
        let r = Float(rgb.red) / 255, g = Float(rgb.green) / 255, b = Float(rgb.blue) / 255
        let maximum = max(r, g, b), minimum = min(r, g, b)
        let delta = maximum - minimum
        var hue: Float = 0, saturation: Float = 0
        let lightness = (maximum + minimum) / 2
        if maximum != minimum {
            if maximum == r {
                hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
            } else if maximum == g {
                hue = ((b - r) / delta) + 2
            } else {
                hue = ((r - g) / delta) + 4
            }
            saturation = delta / (1 - abs(2 * lightness - 1))
        }
        hue = (hue * 60).truncatingRemainder(dividingBy: 360)
        if hue < 0 { hue += 360 }
        return HSL(hue: min(max(hue, 0), 360), saturation: min(max(saturation, 0), 1), lightness: min(max(lightness, 0), 1))
    }

    /// `ColorUtils.HSLToColor`.
    static func fromHSL(_ hsl: HSL) -> RGB {
        let h = hsl.hue, s = hsl.saturation, l = hsl.lightness
        let c = (1 - abs(2 * l - 1)) * s
        let m = l - 0.5 * c
        let x = c * (1 - abs((h / 60).truncatingRemainder(dividingBy: 2) - 1))
        func round255(_ value: Float) -> Int { Int((255 * value + 0.5).rounded(.down)) }
        let channels: (Float, Float, Float)
        switch Int(h) / 60 {
        case 0: channels = (c + m, x + m, m)
        case 1: channels = (x + m, c + m, m)
        case 2: channels = (m, c + m, x + m)
        case 3: channels = (m, x + m, c + m)
        case 4: channels = (x + m, m, c + m)
        case 5, 6: channels = (c + m, m, x + m)
        default: channels = (0, 0, 0)
        }
        func clamp(_ value: Int) -> Int { min(max(value, 0), 255) }
        return RGB(clamp(round255(channels.0)), clamp(round255(channels.1)), clamp(round255(channels.2)))
    }

    /// `ColorUtils.calculateContrast` for two opaque colours.
    static func contrast(_ foreground: RGB, _ background: RGB) -> Double {
        let first = ColorMath.relativeLuminance(red: Double(foreground.red) / 255, green: Double(foreground.green) / 255, blue: Double(foreground.blue) / 255) + 0.05
        let second = ColorMath.relativeLuminance(red: Double(background.red) / 255, green: Double(background.green) / 255, blue: Double(background.blue) / 255) + 0.05
        return max(first, second) / min(first, second)
    }
}

// MARK: - Palette

/// The part of AndroidX Palette the accent needs: median-cut the artwork into at most 16 colours
/// (`ColorCutQuantizer`, 5 bits a channel, near-black, near-white and skin tones filtered out),
/// then pick the vibrant swatch, else the dark vibrant one, else the most common colour.
enum ArtworkPalette {
    struct Swatch: Equatable {
        var rgb: RGB
        var population: Int
        var hsl: ArtworkAccent.HSL
    }

    static let maximumColorCount = 16
    /// Palette's `DEFAULT_RESIZE_BITMAP_AREA`.
    static let resizeArea = 112 * 112

    /// The accent's source colour from RGBA8 pixels: vibrant → dark vibrant → dominant.
    static func accentSource(rgba pixels: [UInt8]) -> RGB? {
        let swatches = swatches(rgba: pixels)
        let picks = targets(swatches)
        return picks.vibrant?.rgb ?? picks.darkVibrant?.rgb ?? swatches.max { $0.population < $1.population }?.rgb
    }

    static func swatches(rgba pixels: [UInt8]) -> [Swatch] {
        var histogram: [Int: Int] = [:]
        var index = 0
        while index + 3 < pixels.count {
            if pixels[index + 3] >= 128 {
                let key = (Int(pixels[index]) >> 3) << 10 | (Int(pixels[index + 1]) >> 3) << 5 | Int(pixels[index + 2]) >> 3
                if !isFiltered(quantized: key) { histogram[key, default: 0] += 1 }
            }
            index += 4
        }
        let colors = histogram.map { (key: $0.key, count: $0.value) }
        if colors.count <= maximumColorCount {
            return colors.map { swatch(red: ($0.key >> 10) & 31, green: ($0.key >> 5) & 31, blue: $0.key & 31, population: $0.count) }
        }
        var boxes = [Box(colors: colors)]
        while boxes.count < maximumColorCount {
            guard let largest = boxes.indices.filter({ boxes[$0].canSplit }).max(by: { boxes[$0].volume < boxes[$1].volume }) else { break }
            let (first, second) = boxes[largest].split()
            boxes[largest] = first
            boxes.append(second)
        }
        return boxes.map(\.average).filter { !isFiltered($0.rgb, $0.hsl) }
    }

    /// Palette's vibrant targets, matched in its order (light vibrant, vibrant, dark vibrant);
    /// each takes a swatch the earlier ones didn't.
    static func targets(_ swatches: [Swatch]) -> (lightVibrant: Swatch?, vibrant: Swatch?, darkVibrant: Swatch?) {
        var used: [Swatch] = []
        func pick(lightness: (min: Float, target: Float, max: Float)) -> Swatch? {
            let match = best(swatches, saturation: (0.35, 1, 1), lightness: lightness, excluding: used)
            if let match { used.append(match) }
            return match
        }
        let light = pick(lightness: (0.55, 0.74, 1))
        let vibrant = pick(lightness: (0.3, 0.5, 0.7))
        let dark = pick(lightness: (0, 0.26, 0.45))
        return (light, vibrant, dark)
    }

    private static func best(
        _ swatches: [Swatch],
        saturation: (min: Float, target: Float, max: Float),
        lightness: (min: Float, target: Float, max: Float),
        excluding: [Swatch]
    ) -> Swatch? {
        let maxPopulation = Float(swatches.map(\.population).max() ?? 1)
        return swatches
            .filter { !excluding.contains($0) }
            .filter { (saturation.min...saturation.max).contains($0.hsl.saturation) && (lightness.min...lightness.max).contains($0.hsl.lightness) }
            .max { score($0, saturation.target, lightness.target, maxPopulation) < score($1, saturation.target, lightness.target, maxPopulation) }
    }

    private static func score(_ swatch: Swatch, _ saturation: Float, _ lightness: Float, _ maxPopulation: Float) -> Float {
        0.24 * (1 - abs(swatch.hsl.saturation - saturation))
            + 0.52 * (1 - abs(swatch.hsl.lightness - lightness))
            + 0.24 * Float(swatch.population) / maxPopulation
    }

    private static func swatch(red: Int, green: Int, blue: Int, population: Int) -> Swatch {
        let rgb = RGB(expand(red), expand(green), expand(blue))
        return Swatch(rgb: rgb, population: population, hsl: ArtworkAccent.toHSL(rgb))
    }

    /// 5-bit channel back to 8 bits, as `ColorCutQuantizer.modifyWordWidth` does.
    private static func expand(_ value: Int) -> Int { value << 3 }

    private static func isFiltered(quantized key: Int) -> Bool {
        let rgb = RGB(expand((key >> 10) & 31), expand((key >> 5) & 31), expand(key & 31))
        return isFiltered(rgb, ArtworkAccent.toHSL(rgb))
    }

    /// Palette's default filter: not black, not white, not the "I line" of skin tones.
    private static func isFiltered(_ rgb: RGB, _ hsl: ArtworkAccent.HSL) -> Bool {
        hsl.lightness <= 0.05 || hsl.lightness >= 0.95 || (hsl.hue >= 10 && hsl.hue <= 37 && hsl.saturation <= 0.82)
    }

    /// A median-cut box over 5-bit colours.
    private struct Box {
        var colors: [(key: Int, count: Int)]

        private func channel(_ key: Int, _ dimension: Int) -> Int { (key >> (10 - 5 * dimension)) & 31 }

        private func range(_ dimension: Int) -> (min: Int, max: Int) {
            var low = 31, high = 0
            for color in colors {
                let value = channel(color.key, dimension)
                low = Swift.min(low, value)
                high = Swift.max(high, value)
            }
            return (low, high)
        }

        var canSplit: Bool { colors.count > 1 }

        var volume: Int {
            (0..<3).reduce(1) { product, dimension in
                let bounds = range(dimension)
                return product * (bounds.max - bounds.min + 1)
            }
        }

        /// Splits along the longest dimension at the population's median.
        func split() -> (Box, Box) {
            let lengths = (0..<3).map { dimension -> Int in
                let bounds = range(dimension)
                return bounds.max - bounds.min
            }
            let dimension = lengths.firstIndex(of: lengths.max() ?? 0) ?? 0
            let sorted = colors.sorted { channel($0.key, dimension) < channel($1.key, dimension) }
            let total = sorted.reduce(0) { $0 + $1.count }
            var running = 0
            var cut = 0
            for (index, color) in sorted.enumerated() {
                running += color.count
                if running >= total / 2 {
                    cut = index
                    break
                }
            }
            cut = Swift.min(Swift.max(cut, 0), sorted.count - 2)
            return (Box(colors: Array(sorted[...cut])), Box(colors: Array(sorted[(cut + 1)...])))
        }

        var average: Swatch {
            var red = 0, green = 0, blue = 0, population = 0
            for color in colors {
                red += channel(color.key, 0) * color.count
                green += channel(color.key, 1) * color.count
                blue += channel(color.key, 2) * color.count
                population += color.count
            }
            let count = Swift.max(population, 1)
            func average(_ sum: Int) -> Int {
                Int((Double(sum) / Double(count)).rounded()) << 3
            }
            let rgb = RGB(average(red), average(green), average(blue))
            return Swatch(rgb: rgb, population: population, hsl: ArtworkAccent.toHSL(rgb))
        }
    }

    /// RGBA8 pixels of `image` scaled to about `resizeArea` pixels, as Palette scales the bitmap.
    static func pixels(of image: UIImage) -> [UInt8]? {
        guard let cgImage = image.cgImage else { return nil }
        let area = Double(cgImage.width * cgImage.height)
        let scale = area > Double(resizeArea) ? (Double(resizeArea) / area).squareRoot() : 1
        let width = max(Int((Double(cgImage.width) * scale).rounded()), 1)
        let height = max(Int((Double(cgImage.height) * scale).rounded()), 1)
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = buffer.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? buffer : nil
    }
}

// MARK: - View support

extension View {
    /// Android's `rememberArtworkAccent`: starts with, and falls back to, Hydra's white primary so
    /// the button never flashes an unreadable colour, then eases into the artwork's accent.
    func artworkAccent(_ imageUrl: String?, into accent: Binding<AccentColors>) -> some View {
        modifier(ArtworkAccentLoader(imageUrl: imageUrl, accent: accent))
    }
}

private struct ArtworkAccentLoader: ViewModifier {
    let imageUrl: String?
    @Binding var accent: AccentColors
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.task(id: imageUrl) {
            if accent != .default { accent = .default }
            guard let request = RemoteImageRequest(imageUrl),
                  let image = try? await RemoteImageLoader.shared.image(for: request) else { return }
            let target = await Task.detached(priority: .utility) {
                ArtworkPalette.pixels(of: image)
                    .flatMap(ArtworkPalette.accentSource(rgba:))
                    .flatMap(ArtworkAccent.accentColors)
            }.value
            guard !Task.isCancelled else { return }
            withAnimation(HydraMotion.animation(.easeInOut(duration: 0.45), reduceMotion: reduceMotion)) {
                accent = target ?? .default
            }
        }
    }
}
