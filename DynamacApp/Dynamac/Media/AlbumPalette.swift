import AppKit

/// The few colors that actually make up a cover, found with a small hue histogram. Cheap enough to run once
/// per track: the cover is shrunk to 32 by 32 pixels first.
enum AlbumPalette {
    /// Up to `count` colors, ordered from darkest to lightest. Gray covers give real grays, never a stand-in.
    static func extract(from image: CGImage, count: Int = 5) -> [NSColor] {
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return [] }

        struct Bucket { var weight = 0.0; var r = 0.0; var g = 0.0; var b = 0.0; var hue = 0.0 }
        var buckets: [Int: Bucket] = [:]
        var grayR = 0.0, grayG = 0.0, grayB = 0.0, grayCount = 0.0
        var tones: [(luma: Double, r: Double, g: Double, b: Double)] = []

        for index in 0..<(side * side) {
            let alpha = Double(pixels[index * 4 + 3]) / 255
            guard alpha > 0.5 else { continue }
            let r = Double(pixels[index * 4]) / 255 / alpha, g = Double(pixels[index * 4 + 1]) / 255 / alpha, b = Double(pixels[index * 4 + 2]) / 255 / alpha
            let color = NSColor(deviceRed: min(1, r), green: min(1, g), blue: min(1, b), alpha: 1)
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            color.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            tones.append((0.2126 * r + 0.7152 * g + 0.0722 * b, r, g, b))
            if s < 0.18 || v < 0.1 { grayR += r; grayG += g; grayB += b; grayCount += 1; continue }
            // 12 hues, 2 saturation bands, 3 brightness bands.
            let key = Int(h * 12) % 12 * 6 + (s > 0.5 ? 3 : 0) + min(2, Int(v * 3))
            var bucket = buckets[key] ?? Bucket()
            let weight = (0.35 + Double(s)) * (0.5 + 0.5 * Double(v))
            bucket.weight += weight; bucket.r += r * weight; bucket.g += g * weight; bucket.b += b * weight
            bucket.hue += Double(h) * weight
            buckets[key] = bucket
        }

        // Pick the heaviest buckets whose hues are not near-duplicates of one already chosen.
        var chosen: [(color: NSColor, hue: Double)] = []
        for bucket in buckets.values.sorted(by: { $0.weight > $1.weight }) {
            let hue = bucket.hue / bucket.weight
            if chosen.contains(where: { abs($0.hue - hue) < 0.05 || abs($0.hue - hue) > 0.95 }) { continue }
            chosen.append((NSColor(deviceRed: bucket.r / bucket.weight, green: bucket.g / bucket.weight, blue: bucket.b / bucket.weight, alpha: 1), hue))
            if chosen.count == count { break }
        }

        var colors = chosen.map(\.color)
        if colors.isEmpty {
            // No color to speak of: use the cover's own tones, darkest to lightest.
            let sorted = tones.sorted { $0.luma < $1.luma }
            guard !sorted.isEmpty else { return [] }
            return (0..<count).map { step in
                let slice = sorted[min(sorted.count - 1, step * sorted.count / count + sorted.count / (count * 2))]
                return NSColor(deviceRed: slice.r, green: slice.g, blue: slice.b, alpha: 1)
            }
        }
        // Fewer distinct colors than bands: add real shades of what is there, not unrelated hues.
        var shade = 0
        while colors.count < count {
            let base = colors[shade % max(1, chosen.count)].usingColorSpace(.deviceRGB) ?? colors[0]
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            base.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            let lighter = shade % 2 == 0
            colors.append(NSColor(hue: h, saturation: lighter ? s * 0.55 : min(1, s * 1.05), brightness: lighter ? min(1, v + 0.25) : max(0.12, v * 0.5), alpha: 1))
            shade += 1
        }
        return colors.sorted { brightness($0) < brightness($1) }
    }

    private static func brightness(_ color: NSColor) -> CGFloat {
        let c = color.usingColorSpace(.deviceRGB) ?? color
        return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
    }
}

extension NSImage {
    /// The cover's palette, computed off the main thread.
    func palette(completion: @escaping ([NSColor]) -> Void) {
        guard let cgImage = cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            DispatchQueue.main.async { completion([]) }
            return
        }
        DispatchQueue.global(qos: .utility).async {
            let colors = AlbumPalette.extract(from: cgImage)
            DispatchQueue.main.async { completion(colors) }
        }
    }
}
