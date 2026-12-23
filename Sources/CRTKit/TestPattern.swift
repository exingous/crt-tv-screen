import CoreGraphics

/// A still image for lining up the picture with the edges of the tube.
public enum TestPattern {
    public static func image(for desktop: DesktopSize) -> CGImage? {
        let width = desktop.pixelWidth, height = desktop.pixelHeight
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let unit = Double(height) / 12
        func gray(_ value: Double) -> CGColor { CGColor(srgbRed: value, green: value, blue: value, alpha: 1) }

        context.setFillColor(gray(0.12))
        context.fill(bounds)

        // Square grid: the cells look square when the proportions are right.
        context.setStrokeColor(gray(0.45))
        context.setLineWidth(Double(height) / 240)
        for column in 1..<16 {
            context.move(to: CGPoint(x: Double(column) * unit, y: 0))
            context.addLine(to: CGPoint(x: Double(column) * unit, y: bounds.maxY))
        }
        for row in 1..<12 {
            context.move(to: CGPoint(x: 0, y: Double(row) * unit))
            context.addLine(to: CGPoint(x: bounds.maxX, y: Double(row) * unit))
        }
        context.strokePath()

        // Color bars.
        let colors: [(Double, Double, Double)] = [
            (0.75, 0.75, 0.75), (0.75, 0.75, 0), (0, 0.75, 0.75), (0, 0.75, 0),
            (0.75, 0, 0.75), (0.75, 0, 0), (0, 0, 0.75), (0, 0, 0),
        ]
        for (index, color) in colors.enumerated() {
            context.setFillColor(CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 1))
            context.fill(CGRect(x: (4 + Double(index)) * unit, y: 5 * unit, width: unit, height: 2 * unit))
        }

        context.setStrokeColor(gray(1))
        context.setLineWidth(Double(height) / 120)
        context.strokeEllipse(in: CGRect(x: 3 * unit, y: unit, width: 10 * unit, height: 10 * unit))

        // The outer frame must end up just inside the bezel on all four sides.
        let frameWidth = Double(height) / 60
        context.setLineWidth(frameWidth)
        context.stroke(bounds.insetBy(dx: frameWidth / 2, dy: frameWidth / 2))
        return context.makeImage()
    }
}
