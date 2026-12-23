// Draws the app icon and writes Resources/AppIcon.icns and docs/icon.png.
// Usage: swift scripts/make-icon.swift

import CoreGraphics
import Foundation
import ImageIO

let size = 1024.0
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) -> CGColor {
    CGColor(colorSpace: sRGB, components: [red, green, blue, alpha])!
}

func makeContext(_ side: Int) -> CGContext {
    CGContext(
        data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
        space: sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
}

extension CGContext {
    func fill(_ path: CGPath, from top: CGColor, to bottom: CGColor) {
        let gradient = CGGradient(colorsSpace: sRGB, colors: [top, bottom] as CFArray, locations: [0, 1])!
        let box = path.boundingBox
        saveGState()
        addPath(path)
        clip()
        drawLinearGradient(
            gradient, start: CGPoint(x: 0, y: box.maxY), end: CGPoint(x: 0, y: box.minY), options: []
        )
        restoreGState()
    }

    func fill(_ path: CGPath, _ color: CGColor) {
        addPath(path)
        setFillColor(color)
        fillPath()
    }
}

func rounded(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double) -> CGPath {
    CGPath(
        roundedRect: CGRect(x: x, y: y, width: width, height: height),
        cornerWidth: radius, cornerHeight: radius, transform: nil
    )
}

/// A tube face: a rectangle whose sides bulge outward.
func tube(_ rect: CGRect, bulge: Double) -> CGPath {
    let radius = 56.0
    let path = CGMutablePath()
    path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
    path.addQuadCurve(to: CGPoint(x: rect.maxX - radius, y: rect.minY), control: CGPoint(x: rect.midX, y: rect.minY - bulge))
    path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + radius), control: CGPoint(x: rect.maxX, y: rect.minY))
    path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY - radius), control: CGPoint(x: rect.maxX + bulge, y: rect.midY))
    path.addQuadCurve(to: CGPoint(x: rect.maxX - radius, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
    path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.maxY + bulge))
    path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - radius), control: CGPoint(x: rect.minX, y: rect.maxY))
    path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + radius), control: CGPoint(x: rect.minX - bulge, y: rect.midY))
    path.addQuadCurve(to: CGPoint(x: rect.minX + radius, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
    path.closeSubpath()
    return path
}

func pine(x: Double, base: Double, height: Double) -> CGPath {
    let path = CGMutablePath()
    for tier in 0..<3 {
        let bottom = base + height * 0.24 * Double(tier)
        let halfWidth = height * (0.3 - 0.07 * Double(tier))
        path.move(to: CGPoint(x: x - halfWidth, y: bottom))
        path.addLine(to: CGPoint(x: x + halfWidth, y: bottom))
        path.addLine(to: CGPoint(x: x, y: bottom + height * 0.5))
        path.closeSubpath()
    }
    return path
}

func drawScene(in context: CGContext, _ screen: CGRect) {
    context.fill(CGPath(rect: screen.insetBy(dx: -40, dy: -40), transform: nil),
                 from: color(0.03, 0.06, 0.2), to: color(0.16, 0.3, 0.52))

    // Northern lights.
    for (index, tint) in [color(0.2, 0.95, 0.65, 0.75), color(0.55, 0.4, 1, 0.6)].enumerated() {
        let y = screen.maxY - 150 - Double(index) * 62
        let curtain = CGMutablePath()
        curtain.move(to: CGPoint(x: screen.minX - 40, y: y))
        curtain.addCurve(
            to: CGPoint(x: screen.maxX + 40, y: y + 30),
            control1: CGPoint(x: screen.midX - 90, y: y + 110), control2: CGPoint(x: screen.midX + 60, y: y - 100)
        )
        curtain.addLine(to: CGPoint(x: screen.maxX + 40, y: y + 160))
        curtain.addCurve(
            to: CGPoint(x: screen.minX - 40, y: y + 130),
            control1: CGPoint(x: screen.midX + 60, y: y + 30), control2: CGPoint(x: screen.midX - 90, y: y + 240)
        )
        curtain.closeSubpath()
        context.fill(curtain, from: tint.copy(alpha: 0)!, to: tint)
    }

    // Snowy hill and pines.
    let hill = CGMutablePath()
    hill.move(to: CGPoint(x: screen.minX - 40, y: screen.minY - 40))
    hill.addLine(to: CGPoint(x: screen.minX - 40, y: screen.minY + 110))
    hill.addCurve(
        to: CGPoint(x: screen.maxX + 40, y: screen.minY + 90),
        control1: CGPoint(x: screen.midX - 80, y: screen.minY + 190), control2: CGPoint(x: screen.midX + 60, y: screen.minY + 50)
    )
    hill.addLine(to: CGPoint(x: screen.maxX + 40, y: screen.minY - 40))
    hill.closeSubpath()
    for (offset, height) in [(110.0, 210.0), (225, 150), (500, 180), (600, 250)] {
        context.fill(pine(x: screen.minX + offset, base: screen.minY + 95, height: height), color(0.04, 0.12, 0.2))
    }
    context.fill(hill, from: color(0.93, 0.97, 1), to: color(0.6, 0.75, 0.92))

    // Snowflakes.
    let flakes: [(Double, Double, Double)] = [
        (70, 400, 11), (170, 300, 14), (255, 430, 9), (310, 235, 13), (390, 370, 16), (455, 270, 10),
        (530, 440, 12), (585, 350, 9), (650, 410, 14), (350, 150, 11), (180, 180, 9), (450, 160, 13),
    ]
    for (x, y, radius) in flakes {
        let circle = CGRect(x: screen.minX + x - radius, y: screen.minY + y - radius, width: radius * 2, height: radius * 2)
        context.fill(CGPath(ellipseIn: circle, transform: nil), color(1, 1, 1, 0.95))
    }

    // Scan lines.
    context.setFillColor(color(0, 0, 0, 0.13))
    for y in stride(from: screen.minY - 40, to: screen.maxY + 40, by: 16) {
        context.fill(CGRect(x: screen.minX - 40, y: y, width: screen.width + 80, height: 6))
    }
}

func drawIcon(in context: CGContext) {
    // Background plate, following the macOS icon grid.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0, 0, 0, 0.35))
    context.fill(rounded(100, 100, 824, 824, 186), color(0.2, 0.45, 0.7))
    context.restoreGState()
    context.fill(rounded(100, 100, 824, 824, 186), from: color(0.62, 0.83, 0.96), to: color(0.16, 0.38, 0.66))

    // Cabinet.
    context.fill(rounded(270, 176, 120, 60, 20), color(0.07, 0.08, 0.1))
    context.fill(rounded(634, 176, 120, 60, 20), color(0.07, 0.08, 0.1))
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -14), blur: 34, color: color(0.02, 0.08, 0.2, 0.55))
    context.fill(rounded(162, 206, 700, 640, 62), color(0.15, 0.16, 0.19))
    context.restoreGState()
    context.fill(rounded(162, 206, 700, 640, 62), from: color(0.29, 0.31, 0.35), to: color(0.11, 0.12, 0.15))

    // Tube.
    let screen = CGRect(x: 212, y: 330, width: 600, height: 462)
    context.fill(tube(screen.insetBy(dx: -14, dy: -14), bulge: 14), color(0.03, 0.03, 0.05))
    context.saveGState()
    context.addPath(tube(screen, bulge: 12))
    context.clip()
    // The scene is laid out on a slightly larger canvas than the tube.
    drawScene(in: context, screen.insetBy(dx: -50, dy: 0))
    let glare = CGMutablePath()
    glare.addLines(between: [
        CGPoint(x: 212, y: 830), CGPoint(x: 470, y: 830), CGPoint(x: 330, y: 300), CGPoint(x: 180, y: 300),
    ])
    glare.closeSubpath()
    context.fill(glare, from: color(1, 1, 1, 0.2), to: color(1, 1, 1, 0))
    context.restoreGState()

    // Controls: speaker grille, buttons and power light.
    for index in 0..<9 {
        context.fill(rounded(222 + Double(index) * 24, 240, 10, 48, 5), color(0.04, 0.05, 0.06))
    }
    for index in 0..<3 {
        context.fill(rounded(520 + Double(index) * 74, 254, 54, 20, 10), color(0.45, 0.48, 0.53))
    }
    context.fill(CGPath(ellipseIn: CGRect(x: 764, y: 248, width: 32, height: 32), transform: nil), color(0.25, 0.95, 0.6))
}

func write(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    let destination = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Could not write \(path)") }
}

func icon(side: Int) -> CGImage {
    let context = makeContext(side)
    context.interpolationQuality = .high
    context.scaleBy(x: Double(side) / size, y: Double(side) / size)
    drawIcon(in: context)
    return context.makeImage()!
}

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }
for points in [16, 32, 128, 256, 512] {
    write(icon(side: points), to: iconset.appendingPathComponent("icon_\(points)x\(points).png").path)
    write(icon(side: points * 2), to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png").path)
}
write(icon(side: 512), to: "docs/icon.png")

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["--convert", "icns", "--output", "Resources/AppIcon.icns", iconset.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
