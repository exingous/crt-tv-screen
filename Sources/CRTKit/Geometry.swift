import CoreGraphics

public enum Geometry {
    /// The part of a `width` by `height` signal that is visible on the tube,
    /// aligned to whole pixels. The origin is the top-left corner.
    public static func visibleRect(width: Int, height: Int, insets: Insets) -> CGRect {
        func clamp(_ value: Double) -> Double {
            min(max(value, Insets.range.lowerBound), Insets.range.upperBound)
        }
        let left = (Double(width) * clamp(insets.left)).rounded()
        let right = (Double(width) * (1 - clamp(insets.right))).rounded()
        let top = (Double(height) * clamp(insets.top)).rounded()
        let bottom = (Double(height) * (1 - clamp(insets.bottom))).rounded()
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Where to put the TV's own display so that it touches the rest of the
    /// arrangement at a single corner.
    ///
    /// macOS requires displays to be connected, but the pointer should not
    /// wander onto the TV's display: the desktop shown there belongs to the
    /// virtual display. A corner is the smallest possible opening.
    public static func secludedOrigin(besides others: [CGRect]) -> CGPoint {
        let anchor = others.max { a, b in
            (a.maxY, a.maxX) < (b.maxY, b.maxX)
        }
        return anchor.map { CGPoint(x: $0.maxX, y: $0.maxY) } ?? .zero
    }
}
