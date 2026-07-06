// Draws the MemManager app icon: a memory chip holding a pressure gauge,
// on the standard macOS squircle. Run via scripts/make-icon.sh, which
// renders the 1024px master and packs the .icns.
//
//   swift scripts/make-icon.swift <output-1024.png>

import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: 1024, height: 1024)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

// Background squircle (Apple icon grid: 824pt centered on the 1024 canvas).
let squircle = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 185, yRadius: 185)
NSGradient(starting: rgb(0x0E1740), ending: rgb(0x4A6BFC))!.draw(in: squircle, angle: 90)

// Chip pins (drawn first, behind the body), four per side.
let body = NSRect(x: 280, y: 280, width: 464, height: 464)
let pin = NSColor.white.withAlphaComponent(0.92)
let pinCenters: [CGFloat] = [352, 458.67, 565.33, 672]
for c in pinCenters {
    for r in [NSRect(x: c - 20, y: body.maxY - 20, width: 40, height: 56),   // top
              NSRect(x: c - 20, y: body.minY - 36, width: 40, height: 56),   // bottom
              NSRect(x: body.maxX - 20, y: c - 20, width: 56, height: 40),   // right
              NSRect(x: body.minX - 36, y: c - 20, width: 56, height: 40)] { // left
        pin.setFill()
        NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).fill()
    }
}

// Chip body with a soft drop shadow.
NSGraphicsContext.current?.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.shadowBlurRadius = 26
shadow.set()
NSColor.white.setFill()
NSBezierPath(roundedRect: body, xRadius: 64, yRadius: 64).fill()
NSGraphicsContext.current?.restoreGraphicsState()

// Pressure gauge inside the chip: green → amber → red sweep.
let center = NSPoint(x: 512, y: 478)
let radius: CGFloat = 130
func arc(_ from: CGFloat, _ to: CGFloat, _ color: NSColor) {
    let p = NSBezierPath()
    p.appendArc(withCenter: center, radius: radius, startAngle: from, endAngle: to, clockwise: true)
    p.lineWidth = 46
    p.lineCapStyle = .round
    color.setStroke()
    p.stroke()
}
arc(160, 100, rgb(0x30D158))   // green (normal)
arc(100, 55, rgb(0xFFB340))    // amber (warning)
arc(55, 20, rgb(0xFF5B4D))     // red (critical)

// Needle resting in the green zone, with a hub.
let navy = rgb(0x1B2559)
let angle: CGFloat = 128 * .pi / 180
let needle = NSBezierPath()
needle.move(to: center)
needle.line(to: NSPoint(x: center.x + cos(angle) * (radius - 24),
                        y: center.y + sin(angle) * (radius - 24)))
needle.lineWidth = 22
needle.lineCapStyle = .round
navy.setStroke()
needle.stroke()
navy.setFill()
NSBezierPath(ovalIn: NSRect(x: center.x - 30, y: center.y - 30, width: 60, height: 60)).fill()
NSColor.white.setFill()
NSBezierPath(ovalIn: NSRect(x: center.x - 11, y: center.y - 11, width: 22, height: 22)).fill()

NSGraphicsContext.current?.flushGraphics()
NSGraphicsContext.restoreGraphicsState()

try rep.representation(using: .png, properties: [:])!
    .write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
