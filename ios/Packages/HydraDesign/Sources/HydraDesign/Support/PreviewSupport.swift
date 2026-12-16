import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension View {
    /// Previews on Hydra's dark background, padded and centred.
    func hydraPreviewBackground() -> some View {
        padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HydraColors.background)
            .foregroundStyle(HydraColors.muted)
            .preferredColorScheme(.dark)
    }
}

/// Artwork stand-in for previews and the catalog: a flat two-tone tile, no network.
struct PreviewArt: View {
    var top = Color(hex: 0x1B4B52)
    var bottom = Color(hex: 0x0B1F24)

    var body: some View {
        VStack(spacing: 0) {
            top
            bottom.frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}

/// A looping GIF made on the spot for previews and the catalog, as a `data:` URL `RemoteImage`
/// loads without a network: a bar that steps across a dark tile, one frame per `delays` entry.
enum PreviewAnimation {
    static func gifURL(delays: [Double] = [0.4, 0.4, 0.4, 0.4], size: CGSize = CGSize(width: 96, height: 64)) -> String? {
        let data = NSMutableData()
        guard delays.count > 1,
              let destination = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, delays.count, nil)
        else { return nil }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        for (index, delay) in delays.enumerated() {
            let frame = renderer.image { context in
                UIColor(red: 0.07, green: 0.19, blue: 0.21, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                UIColor(red: 0.16, green: 0.79, blue: 0.71, alpha: 1).setFill()
                let width = size.width / CGFloat(delays.count)
                context.fill(CGRect(x: width * CGFloat(index), y: 0, width: width, height: size.height))
            }
            guard let cgImage = frame.cgImage else { return nil }
            CGImageDestinationAddImage(destination, cgImage, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { return nil }
        return "data:image/gif;base64," + (data as Data).base64EncodedString()
    }
}
