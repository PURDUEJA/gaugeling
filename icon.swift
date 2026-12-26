// Draws the app icon: swift icon.swift <output.png>
import AppKit

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

NSColor(red: 0.10, green: 0.10, blue: 0.14, alpha: 1).setFill()
NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()

func arc(_ radius: CGFloat, _ fraction: CGFloat, _ color: NSColor) {
    let path = NSBezierPath()
    path.appendArc(withCenter: NSPoint(x: 512, y: 490), radius: radius, startAngle: 225, endAngle: 225 - 270 * fraction, clockwise: true)
    path.lineWidth = 64
    path.lineCapStyle = .round
    color.setStroke()
    path.stroke()
}
arc(275, 1, NSColor(white: 1, alpha: 0.10))
arc(275, 0.72, NSColor(red: 0.55, green: 0.36, blue: 1, alpha: 1))
arc(165, 1, NSColor(white: 1, alpha: 0.10))
arc(165, 0.5, NSColor(red: 0.20, green: 0.78, blue: 0.82, alpha: 1))

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
