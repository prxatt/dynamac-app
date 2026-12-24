//
//  NSImage+AverageColor.swift
//  Dynamac — album-art colour sampling.
//

import AppKit

extension NSImage {
    /// Samples the image on a background queue and calls back on the main queue with
    /// a representative colour: the average of a sparse grid of pixels, with the
    /// saturation lifted a little and the brightness kept out of the murk.
    /// Calls back with nil if the image has no readable bitmap.
    func averageColor(completion: @escaping (NSColor?) -> Void) {
        guard let cgImage = cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let color = Self.sampledColor(from: cgImage)
            DispatchQueue.main.async { completion(color) }
        }
    }

    private static func sampledColor(from image: CGImage) -> NSColor? {
        let side = 24
        let bytesPerPixel = 4
        var pixels = [UInt8](repeating: 0, count: side * side * bytesPerPixel)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * bytesPerPixel,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .low
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }

        var red = 0.0, green = 0.0, blue = 0.0, count = 0.0
        for y in stride(from: 0, to: side, by: 3) {
            for x in stride(from: 0, to: side, by: 3) {
                let offset = (y * side + x) * bytesPerPixel
                let alpha = Double(pixels[offset + 3]) / 255
                guard alpha > 0.05 else { continue }
                red += Double(pixels[offset]) / 255 / alpha
                green += Double(pixels[offset + 1]) / 255 / alpha
                blue += Double(pixels[offset + 2]) / 255 / alpha
                count += 1
            }
        }
        guard count > 0 else { return nil }

        let average = NSColor(
            srgbRed: min(1, red / count),
            green: min(1, green / count),
            blue: min(1, blue / count),
            alpha: 1
        )
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return NSColor(
            hue: hue,
            saturation: min(1, saturation * 1.2),
            brightness: max(brightness, 0.4),
            alpha: 1
        )
    }
}
