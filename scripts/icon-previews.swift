// Renders 3 app-icon design candidates as 512x512 PNGs into dist/icon-previews/
// Run: swift scripts/icon-previews.swift
import Cocoa

let outDir = "dist/icon-previews"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

let px = 512

func makeCanvas() -> NSBitmapImageRep {
    NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
}

func squirclePath(inset: CGFloat = 0) -> NSBezierPath {
    let rect = NSRect(x: inset, y: inset,
                      width: CGFloat(px) - 2 * inset, height: CGFloat(px) - 2 * inset)
    return NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.22, yRadius: rect.width * 0.22)
}

func globeSymbol(pointSize: CGFloat, colors: [NSColor]) -> NSImage? {
    let base = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
    let palette = NSImage.SymbolConfiguration(paletteColors: colors)
    return NSImage(systemSymbolName: "network", accessibilityDescription: nil)?
        .withSymbolConfiguration(base.applying(palette))
}

func drawCentered(_ image: NSImage, dy: CGFloat = 0, fraction: CGFloat = 1.0) {
    let s = image.size
    let origin = NSPoint(x: (CGFloat(px) - s.width) / 2,
                         y: (CGFloat(px) - s.height) / 2 + dy)
    image.draw(at: origin, from: .zero, operation: .sourceOver, fraction: fraction)
}

func render(_ name: String, _ draw: () -> Void) {
    let rep = makeCanvas()
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    let data = rep.representation(using: .png, properties: [:])!
    try! data.write(to: URL(fileURLWithPath: "\(outDir)/\(name).png"))
    print("wrote \(outDir)/\(name).png")
}

// ── Design 1: "Classic" — refreshed take on the current gradient ────────────
// Deep blue → violet diagonal, white globe, soft top glass highlight.
render("design1-classic") {
    let path = squirclePath()
    NSGradient(colors: [
        NSColor(red: 0.05, green: 0.32, blue: 0.98, alpha: 1),
        NSColor(red: 0.36, green: 0.10, blue: 0.92, alpha: 1)
    ], atLocations: [0, 1], colorSpace: .sRGB)!.draw(in: path, angle: -55)

    // Glass highlight: light sweep across the top half
    let highlight = NSBezierPath(ovalIn: NSRect(x: -CGFloat(px) * 0.25, y: CGFloat(px) * 0.52,
                                                width: CGFloat(px) * 1.5, height: CGFloat(px) * 0.85))
    highlight.addClip()
    squirclePath().addClip()
    NSGradient(colors: [
        NSColor.white.withAlphaComponent(0.28),
        NSColor.white.withAlphaComponent(0.02)
    ], atLocations: [0, 1], colorSpace: .sRGB)!
        .draw(in: NSRect(x: 0, y: CGFloat(px) / 2, width: CGFloat(px), height: CGFloat(px) / 2), angle: -90)

    if let sym = globeSymbol(pointSize: CGFloat(px) * 0.52, colors: [.white]) {
        drawCentered(sym, fraction: 0.97)
    }
}

// ── Design 2: "Radar glow" — dark, technical, glowing cyan globe ────────────
// Near-black navy, radial cyan glow, concentric radar rings, gradient globe.
render("design2-radar-glow") {
    let path = squirclePath()
    path.addClip()
    NSColor(red: 0.04, green: 0.06, blue: 0.13, alpha: 1).setFill()
    NSRect(x: 0, y: 0, width: px, height: px).fill()

    // Radial glow behind the globe
    let glow = NSGradient(colors: [
        NSColor(red: 0.10, green: 0.75, blue: 1.0, alpha: 0.55),
        NSColor(red: 0.10, green: 0.45, blue: 1.0, alpha: 0.18),
        NSColor.clear
    ], atLocations: [0, 0.45, 1], colorSpace: .sRGB)!
    glow.draw(in: NSBezierPath(ovalIn: NSRect(x: CGFloat(px) * 0.12, y: CGFloat(px) * 0.12,
                                              width: CGFloat(px) * 0.76, height: CGFloat(px) * 0.76)),
              relativeCenterPosition: .zero)

    // Concentric radar rings
    for (i, alpha) in [0.30, 0.18, 0.10].enumerated() {
        let r = CGFloat(px) * (0.30 + CGFloat(i) * 0.11)
        let ring = NSBezierPath(ovalIn: NSRect(x: CGFloat(px) / 2 - r, y: CGFloat(px) / 2 - r,
                                               width: r * 2, height: r * 2))
        ring.lineWidth = CGFloat(px) * 0.006
        NSColor(red: 0.35, green: 0.85, blue: 1.0, alpha: alpha).setStroke()
        ring.stroke()
    }

    if let sym = globeSymbol(pointSize: CGFloat(px) * 0.5,
                             colors: [NSColor(red: 0.55, green: 0.95, blue: 1.0, alpha: 1)]) {
        // Draw twice for a soft glow effect
        NSGraphicsContext.current?.cgContext.setShadow(
            offset: .zero, blur: CGFloat(px) * 0.05,
            color: NSColor(red: 0.2, green: 0.8, blue: 1.0, alpha: 0.9).cgColor)
        drawCentered(sym)
        NSGraphicsContext.current?.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
        drawCentered(sym, fraction: 0.9)
    }
}

// ── Design 3: "Liquid glass" — matches the app's frosted panel look ─────────
// Pastel cyan→indigo, frosted white circle "puck" behind the globe,
// gradient-tinted globe, bright edge stroke like the panel borders.
render("design3-liquid-glass") {
    let path = squirclePath()
    NSGradient(colors: [
        NSColor(red: 0.62, green: 0.86, blue: 1.0, alpha: 1),
        NSColor(red: 0.46, green: 0.48, blue: 0.98, alpha: 1)
    ], atLocations: [0, 1], colorSpace: .sRGB)!.draw(in: path, angle: -60)

    NSGraphicsContext.saveGraphicsState()
    path.addClip()

    // Frosted glass puck
    let puckR = CGFloat(px) * 0.36
    let puck = NSBezierPath(ovalIn: NSRect(x: CGFloat(px) / 2 - puckR, y: CGFloat(px) / 2 - puckR,
                                           width: puckR * 2, height: puckR * 2))
    NSGraphicsContext.current?.cgContext.setShadow(
        offset: CGSize(width: 0, height: -CGFloat(px) * 0.015),
        blur: CGFloat(px) * 0.06, color: NSColor.black.withAlphaComponent(0.25).cgColor)
    NSColor.white.withAlphaComponent(0.30).setFill()
    puck.fill()
    NSGraphicsContext.current?.cgContext.setShadow(offset: .zero, blur: 0, color: nil)

    // Puck edge highlight (like the app's strokeBorder gradients)
    puck.lineWidth = CGFloat(px) * 0.008
    NSColor.white.withAlphaComponent(0.75).setStroke()
    puck.stroke()

    NSGraphicsContext.restoreGraphicsState()

    if let sym = globeSymbol(pointSize: CGFloat(px) * 0.44,
                             colors: [NSColor(red: 0.10, green: 0.15, blue: 0.55, alpha: 1)]) {
        drawCentered(sym, fraction: 0.92)
    }

    // Outer edge highlight
    let edge = squirclePath(inset: CGFloat(px) * 0.006)
    edge.lineWidth = CGFloat(px) * 0.008
    NSColor.white.withAlphaComponent(0.55).setStroke()
    edge.stroke()
}

print("done")
