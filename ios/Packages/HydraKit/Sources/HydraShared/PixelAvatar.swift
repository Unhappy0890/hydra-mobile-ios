import CoreGraphics
import Foundation

enum PixelAvatar {
    private static let maxGrid = 64

    static func image(svg data: Data) -> CGImage? {
        guard let svg = String(data: data, encoding: .utf8),
              let grid = svg.firstMatch(of: /viewBox="0 0 (\d+) \1"/).flatMap({ Int($0.1) }), (1...maxGrid).contains(grid),
              let context = ChatAvatar.bitmap(width: grid, height: grid) else { return nil }
        let fills = svg.matches(of: /fill="#([0-9a-fA-F]{6})"/).compactMap { UInt32($0.1, radix: 16) }
        let pixels = svg.matches(of: /M(\d+) (\d+)h1v1h-1z/)
        guard fills.count == 2, !pixels.isEmpty else { return nil }
        context.setFillColor(ChatAvatar.color(fills[0]))
        context.fill(CGRect(x: 0, y: 0, width: grid, height: grid))
        context.setFillColor(ChatAvatar.color(fills[1]))
        for pixel in pixels {
            guard let x = Int(pixel.1), let y = Int(pixel.2), x < grid, y < grid else { return nil }
            context.fill(CGRect(x: x, y: grid - 1 - y, width: 1, height: 1))
        }
        return context.makeImage()
    }
}
