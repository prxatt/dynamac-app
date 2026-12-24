// Draws the installer window background: dark glass gradient, the app mark, an arrow to Applications and one line.
// Usage: swift scripts/render-dmg-background.swift out.png   (writes 1320 x 800, shown at 660 x 400)
import AppKit

let out = CommandLine.arguments.dropFirst().first ?? "dmg-background.png"
let size = NSSize(width: 1320, height: 800)
// Exactly 1320 x 800 pixels, whatever the display's scale: the installer window shows it at half size.
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1320, pixelsHigh: 800, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let context = NSGraphicsContext.current!.cgContext

let colors = [NSColor(red: 0.07, green: 0.09, blue: 0.13, alpha: 1).cgColor, NSColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1).cgColor] as CFArray
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height), end: CGPoint(x: size.width, y: 0), options: [])

// Two soft glows, the same warm and cobalt pair the site uses.
func glow(_ center: CGPoint, _ radius: CGFloat, _ color: NSColor) {
    let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color.withAlphaComponent(0.35).cgColor, color.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
    context.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}
glow(CGPoint(x: 260, y: 640), 520, NSColor(red: 1, green: 0.31, blue: 0.02, alpha: 1))
glow(CGPoint(x: 1100, y: 160), 520, NSColor(red: 0.03, green: 0.27, blue: 0.85, alpha: 1))

// Arrow between the two icon positions (app at x 330, Applications at x 990 in 2x space, y centre 420).
context.setStrokeColor(NSColor.white.withAlphaComponent(0.55).cgColor)
context.setLineWidth(6)
context.setLineCap(.round)
context.setLineJoin(.round)
context.move(to: CGPoint(x: 520, y: 430))
context.addLine(to: CGPoint(x: 800, y: 430))
context.strokePath()
context.move(to: CGPoint(x: 764, y: 466))
context.addLine(to: CGPoint(x: 802, y: 430))
context.addLine(to: CGPoint(x: 764, y: 394))
context.strokePath()

func draw(_ text: String, size fontSize: CGFloat, weight: NSFont.Weight, alpha: CGFloat, y: CGFloat) {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: fontSize, weight: weight),
        .foregroundColor: NSColor.white.withAlphaComponent(alpha),
        .paragraphStyle: paragraph,
        .kern: -0.5,
    ]
    (text as NSString).draw(in: NSRect(x: 0, y: y, width: size.width, height: fontSize * 1.4), withAttributes: attributes)
}
draw("Drag DynaMac to Applications", size: 44, weight: .semibold, alpha: 0.92, y: 640)
draw("Free to use. Nothing leaves your Mac unless you turn it on.", size: 26, weight: .regular, alpha: 0.55, y: 110)

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
