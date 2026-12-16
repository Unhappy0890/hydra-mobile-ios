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
struct RGB: Hashable, Sendable {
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

/// The part of AndroidX Palette the accent needs, step for step: `ColorCutQuantizer` median-cuts
/// the artwork into at most 16 colours (5 bits a channel; near-black, near-white and skin tones
/// filtered out), then the vibrant swatch is picked, else the dark vibrant one, else the most
/// common colour. Colours, boxes and swatches are walked in the order Android walks them, so ties
/// break the same way and the result doesn't change from one launch to the next.
enum ArtworkPalette {
    struct Swatch: Equatable {
        var rgb: RGB
        var population: Int
        var hsl: ArtworkAccent.HSL

        init(rgb: RGB, population: Int) {
            self.rgb = rgb
            self.population = population
            hsl = ArtworkAccent.toHSL(rgb)
        }
    }

    static let maximumColorCount = 16
    /// Palette's `DEFAULT_RESIZE_BITMAP_AREA`.
    static let resizeArea = 112 * 112
    /// The size Android's accent asks Coil for (`ImageRequest.size(256)`).
    static let requestSize = 256

    /// The accent's source colour from RGBA8 pixels: vibrant → dark vibrant → dominant.
    static func accentSource(rgba pixels: [UInt8]) -> RGB? {
        let swatches = swatches(rgba: pixels)
        let picks = targets(swatches)
        return picks.vibrant?.rgb ?? picks.darkVibrant?.rgb ?? dominant(swatches)?.rgb
    }

    /// `Palette.findDominantSwatch`: the most populous, the first of equals.
    static func dominant(_ swatches: [Swatch]) -> Swatch? {
        swatches.max { $0.population < $1.population }
    }

    /// `ColorCutQuantizer.getQuantizedColors()` for RGBA8 pixels (straight or premultiplied alpha).
    static func swatches(rgba pixels: [UInt8]) -> [Swatch] {
        var histogram = [Int](repeating: 0, count: 1 << 15)
        var index = 0
        while index + 3 < pixels.count {
            // Android reads unpremultiplied ARGB and ignores alpha; a clear pixel is black there.
            let alpha = Int(pixels[index + 3])
            func channel(_ value: UInt8) -> Int {
                guard alpha > 0, alpha < 255 else { return alpha == 0 ? 0 : Int(value) }
                return min(Int(value) * 255 / alpha, 255)
            }
            histogram[quantize(channel(pixels[index]), channel(pixels[index + 1]), channel(pixels[index + 2]))] += 1
            index += 4
        }
        var colors: [Int] = []
        for key in histogram.indices where histogram[key] > 0 {
            if isFiltered(Swatch(rgb: approximate(key), population: 0)) {
                histogram[key] = 0
            } else {
                colors.append(key)
            }
        }
        if colors.count <= maximumColorCount {
            return colors.map { Swatch(rgb: approximate($0), population: histogram[$0]) }
        }
        var quantizer = MedianCut(colors: colors, histogram: histogram)
        return quantizer.boxes(maximum: maximumColorCount)
            .map { quantizer.average(of: $0) }
            .filter { !isFiltered($0) }
    }

    /// Palette's vibrant targets, scored in its order (light vibrant, vibrant, dark vibrant); each
    /// is exclusive, so a colour one of them took is out for the next.
    static func targets(_ swatches: [Swatch]) -> (lightVibrant: Swatch?, vibrant: Swatch?, darkVibrant: Swatch?) {
        let maxPopulation = Float(dominant(swatches)?.population ?? 1)
        var used: Set<RGB> = []
        func pick(lightness: (min: Float, target: Float, max: Float)) -> Swatch? {
            let target = Target(saturation: (0.35, 1, 1), lightness: lightness)
            var best: (swatch: Swatch, score: Float)?
            for swatch in swatches where target.accepts(swatch) && !used.contains(swatch.rgb) {
                let score = target.score(swatch, maxPopulation: maxPopulation)
                // Java's `maxScoreSwatch == null || score > maxScore`: the first of equals wins.
                if score > best?.score ?? -.infinity { best = (swatch, score) }
            }
            if let best { used.insert(best.swatch.rgb) }
            return best?.swatch
        }
        let light = pick(lightness: (0.55, 0.74, 1))
        let vibrant = pick(lightness: (0.3, 0.5, 0.7))
        let dark = pick(lightness: (0, 0.26, 0.45))
        return (light, vibrant, dark)
    }

    /// A Palette `Target` with the default weights, normalised as `Target.normalizeWeights` does.
    private struct Target {
        var saturation: (min: Float, target: Float, max: Float)
        var lightness: (min: Float, target: Float, max: Float)

        private static let weights: (saturation: Float, lightness: Float, population: Float) = {
            let sum: Float = 0.24 + 0.52 + 0.24
            return (0.24 / sum, 0.52 / sum, 0.24 / sum)
        }()

        func accepts(_ swatch: Swatch) -> Bool {
            swatch.hsl.saturation >= saturation.min && swatch.hsl.saturation <= saturation.max
                && swatch.hsl.lightness >= lightness.min && swatch.hsl.lightness <= lightness.max
        }

        func score(_ swatch: Swatch, maxPopulation: Float) -> Float {
            let weights = Self.weights
            let saturationScore = weights.saturation * (1 - abs(swatch.hsl.saturation - saturation.target))
            let lightnessScore = weights.lightness * (1 - abs(swatch.hsl.lightness - lightness.target))
            let populationScore = weights.population * (Float(swatch.population) / maxPopulation)
            return saturationScore + lightnessScore + populationScore
        }
    }

    /// `quantizeFromRgb888`: 5 bits a channel, red highest.
    static func quantize(_ red: Int, _ green: Int, _ blue: Int) -> Int {
        (red >> 3) << 10 | (green >> 3) << 5 | blue >> 3
    }

    /// `approximateToRgb888`: back to 8 bits a channel, as `modifyWordWidth` shifts up.
    static func approximate(_ key: Int) -> RGB {
        RGB(((key >> 10) & 31) << 3, ((key >> 5) & 31) << 3, (key & 31) << 3)
    }

    /// Palette's default filter: not black, not white, not the "I line" of skin tones.
    private static func isFiltered(_ swatch: Swatch) -> Bool {
        let hsl = swatch.hsl
        return hsl.lightness <= 0.05 || hsl.lightness >= 0.95 || (hsl.hue >= 10 && hsl.hue <= 37 && hsl.saturation <= 0.82)
    }

    /// `ColorCutQuantizer.quantizePixels`: boxes over `colors` (sorted 5-bit keys), split largest
    /// volume first through a heap that orders and iterates exactly like Java's `PriorityQueue`.
    private struct MedianCut {
        struct Box {
            var lower: Int
            var upper: Int
            var population = 0
            var minimum = [31, 31, 31]
            var maximum = [0, 0, 0]

            var volume: Int { (0..<3).reduce(1) { $0 * (maximum[$1] - minimum[$1] + 1) } }
            var canSplit: Bool { upper > lower }
        }

        var colors: [Int]
        let histogram: [Int]

        static func component(_ key: Int, _ dimension: Int) -> Int { (key >> (10 - 5 * dimension)) & 31 }

        func fitted(lower: Int, upper: Int) -> Box {
            var box = Box(lower: lower, upper: upper)
            for index in lower...upper {
                let key = colors[index]
                for dimension in 0..<3 {
                    let value = Self.component(key, dimension)
                    box.minimum[dimension] = min(box.minimum[dimension], value)
                    box.maximum[dimension] = max(box.maximum[dimension], value)
                }
                box.population += histogram[key]
            }
            return box
        }

        mutating func boxes(maximum: Int) -> [Box] {
            var heap = VolumeHeap()
            heap.offer(fitted(lower: 0, upper: colors.count - 1))
            while heap.count < maximum {
                guard var box = heap.poll(), box.canSplit else { break }
                let split = splitPoint(box)
                heap.offer(fitted(lower: split + 1, upper: box.upper))
                box = fitted(lower: box.lower, upper: split)
                heap.offer(box)
            }
            return heap.elements
        }

        /// `Vbox.findSplitPoint`: sorts the box's colours along its longest side (ties going to
        /// red, then green), then cuts where half its population is reached.
        private mutating func splitPoint(_ box: Box) -> Int {
            let lengths = (0..<3).map { box.maximum[$0] - box.minimum[$0] }
            let longest = lengths[0] >= lengths[1] && lengths[0] >= lengths[2] ? 0 : lengths[1] >= lengths[0] && lengths[1] >= lengths[2] ? 1 : 2
            // `modifySignificantOctet`: the longest side becomes the most significant bits.
            func significant(_ key: Int) -> Int {
                let red = Self.component(key, 0), green = Self.component(key, 1), blue = Self.component(key, 2)
                switch longest {
                case 1: return green << 10 | red << 5 | blue
                case 2: return blue << 10 | green << 5 | red
                default: return key
                }
            }
            colors[box.lower...box.upper].sort { significant($0) < significant($1) }
            let midpoint = box.population / 2
            var count = 0
            for index in box.lower...box.upper {
                count += histogram[colors[index]]
                if count >= midpoint { return min(box.upper - 1, index) }
            }
            return box.lower
        }

        /// `Vbox.getAverageColor`, rounding as `Math.round(float)` does.
        func average(of box: Box) -> Swatch {
            var sums = [0, 0, 0]
            var population = 0
            for index in box.lower...box.upper {
                let key = colors[index]
                let count = histogram[key]
                population += count
                for dimension in 0..<3 { sums[dimension] += count * Self.component(key, dimension) }
            }
            let means = sums.map { Int((Float($0) / Float(population) + 0.5).rounded(.down)) }
            return Swatch(rgb: RGB(means[0] << 3, means[1] << 3, means[2] << 3), population: population)
        }
    }

    /// `PriorityQueue<Vbox>` with `VBOX_COMPARATOR_VOLUME` (largest volume first): the same sift
    /// steps, so equal volumes pop, and the boxes come out, in Java's order.
    private struct VolumeHeap {
        private(set) var elements: [MedianCut.Box] = []

        var count: Int { elements.count }

        /// `compare(a, b) = b.volume - a.volume`.
        private static func compare(_ lhs: MedianCut.Box, _ rhs: MedianCut.Box) -> Int { rhs.volume - lhs.volume }

        mutating func offer(_ box: MedianCut.Box) {
            var index = elements.count
            elements.append(box)
            while index > 0 {
                let parent = (index - 1) >> 1
                if Self.compare(box, elements[parent]) >= 0 { break }
                elements[index] = elements[parent]
                index = parent
            }
            elements[index] = box
        }

        mutating func poll() -> MedianCut.Box? {
            guard let first = elements.first else { return nil }
            let last = elements.removeLast()
            if !elements.isEmpty {
                var index = 0
                let half = elements.count >> 1
                while index < half {
                    var child = (index << 1) + 1
                    let right = child + 1
                    if right < elements.count, Self.compare(elements[child], elements[right]) > 0 { child = right }
                    if Self.compare(last, elements[child]) <= 0 { break }
                    elements[index] = elements[child]
                    index = child
                }
                elements[index] = last
            }
            return first
        }
    }

    /// RGBA8 pixels of `image` as Palette sees them: Coil's decode at `requestSize` (fitting
    /// inside it, `Scale.FIT`, smoothly scaled), then `Palette.scaleBitmapDown` to about
    /// `resizeArea` pixels, each side rounded up and sampled without filtering
    /// (`createScaledBitmap(…, false)`).
    static func pixels(of image: UIImage) -> [UInt8]? {
        guard var cgImage = image.cgImage else { return nil }
        let longest = max(cgImage.width, cgImage.height)
        if longest > requestSize {
            let scale = Double(requestSize) / Double(longest)
            let width = max(Int((Double(cgImage.width) * scale).rounded()), 1)
            let height = max(Int((Double(cgImage.height) * scale).rounded()), 1)
            guard let decoded = render(cgImage, width: width, height: height, quality: .high)?.image else { return nil }
            cgImage = decoded
        }
        let area = cgImage.width * cgImage.height
        guard area > resizeArea else { return render(cgImage, width: cgImage.width, height: cgImage.height, quality: .none)?.pixels }
        let ratio = (Double(resizeArea) / Double(area)).squareRoot()
        let width = Int((Double(cgImage.width) * ratio).rounded(.up))
        let height = Int((Double(cgImage.height) * ratio).rounded(.up))
        return render(cgImage, width: width, height: height, quality: .none)?.pixels
    }

    private static func render(_ image: CGImage, width: Int, height: Int, quality: CGInterpolationQuality) -> (pixels: [UInt8], image: CGImage)? {
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = buffer.withUnsafeMutableBytes { bytes -> CGImage? in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            context.interpolationQuality = quality
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return context.makeImage()
        }
        return drawn.map { (buffer, $0) }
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
    /// The artwork whose accent is showing. The task runs again whenever the page comes back from
    /// under a pushed screen; the accent it shows is already this artwork's.
    @State private var shown: String??
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.task(id: imageUrl) {
            guard shown != .some(imageUrl) else { return }
            // Back to Hydra white for the new artwork, easing like every other change.
            if accent != .default {
                withAnimation(HydraMotion.animation(.easeInOut(duration: 0.45), reduceMotion: reduceMotion)) { accent = .default }
            }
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
            shown = imageUrl
        }
    }
}
