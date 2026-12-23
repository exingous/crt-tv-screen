import CoreGraphics
import Metal
import Testing
@testable import CRTKit

@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct RendererTests {
    private let width = 720, height = 480

    /// Renders `draw` through the shader and returns the green channel by row.
    private func render(
        look: Renderer.Look,
        sourceHeight: Int = 480,
        draw: (CGContext) -> Void
    ) throws -> [[UInt8]] {
        let context = try #require(CGContext(
            data: nil, width: width, height: sourceHeight, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        draw(context)

        let renderer = try Renderer()
        let image = try #require(context.makeImage())
        let source = try #require(renderer.makeTexture(from: image))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.pixelFormat, width: width, height: height, mipmapped: false
        )
        descriptor.usage = .renderTarget
        let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let commands = try #require(renderer.device.makeCommandQueue()?.makeCommandBuffer())
        renderer.encode(source, look: look, into: target, using: commands)
        commands.commit()
        commands.waitUntilCompleted()

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        target.getBytes(
            &pixels, bytesPerRow: width * 4,
            from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0
        )
        return (0..<height).map { row in
            (0..<width).map { pixels[(row * width + $0) * 4 + 1] }
        }
    }

    private func fillWhite(_ context: CGContext) {
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
    }

    @Test func pictureFillsExactlyTheVisibleRect() throws {
        var look = Renderer.Look()
        look.insets = Insets(left: 0.05, right: 0.1, top: 0.025, bottom: 0.2)
        let rows = try render(look: look, draw: fillWhite)
        let visible = Geometry.visibleRect(width: width, height: height, insets: look.insets)
        var wrongPixels = 0
        for y in 0..<height {
            for x in 0..<width {
                let isInside = visible.contains(CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5))
                if rows[y][x] != (isInside ? 255 : 0) { wrongPixels += 1 }
            }
        }
        #expect(wrongPixels == 0)
    }

    @Test func pictureIsUpright() throws {
        let rows = try render(look: Renderer.Look()) { context in
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            // Core Graphics counts from the bottom, so this is the top half.
            context.fill(CGRect(x: 0, y: 240, width: 720, height: 240))
        }
        #expect(rows[10][360] == 255)
        #expect(rows[470][360] == 0)
    }

    @Test func flickerReductionSharesThinLinesBetweenFields() throws {
        func brightness(_ strength: Double) throws -> (line: Int, above: Int, below: Int) {
            var look = Renderer.Look()
            look.flickerReduction = strength
            let rows = try render(look: look) { context in
                context.setFillColor(CGColor(gray: 1, alpha: 1))
                context.fill(CGRect(x: 0, y: 239, width: 720, height: 1))
            }
            return (Int(rows[240][360]), Int(rows[239][360]), Int(rows[241][360]))
        }

        let sharp = try brightness(0)
        let soft = try brightness(1)
        #expect(sharp.line > 180)
        #expect(sharp.line > 4 * sharp.above)
        // At full strength both fields carry about the same light.
        #expect(abs(soft.line - (soft.above + soft.below)) < 40)
    }

    @Test func zeroSaturationIsMonochrome() throws {
        var look = Renderer.Look()
        look.saturation = 0
        let rows = try render(look: look) { context in
            context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 720, height: 480))
        }
        #expect(abs(Int(rows[240][360]) - 76) <= 1)
    }

    @Test(arguments: DesktopSize.allCases)
    func testPatternMatchesTheCapturedSize(size: DesktopSize) throws {
        let image = try #require(TestPattern.image(for: size))
        #expect(image.width == size.pixelWidth)
        #expect(image.height == size.pixelHeight)
    }
}
