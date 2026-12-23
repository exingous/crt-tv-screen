import CoreGraphics
import Metal
import Testing
@testable import CRTKit

/// Renders the scene over time and checks that it is safe for tubes and eyes.
@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct WinterSceneTests {
    private static let width = 160, height = 120

    /// Relative brightness of every pixel, one array per frame.
    private func frames(at times: [Double]) throws -> [[Float]] {
        let renderer = try Renderer()
        let queue = try #require(renderer.device.makeCommandQueue())
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.pixelFormat, width: Self.width, height: Self.height, mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        let source = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
        var pixels = [UInt8](repeating: 0, count: Self.width * Self.height * 4)

        return try times.map { time in
            let commands = try #require(queue.makeCommandBuffer())
            let scene = Renderer.SceneUniforms(time: Float(time), opacity: 1, light: 1)
            renderer.encode(source, look: Renderer.Look(), scene: scene, into: target, using: commands)
            commands.commit()
            commands.waitUntilCompleted()
            target.getBytes(
                &pixels, bytesPerRow: Self.width * 4,
                from: MTLRegionMake2D(0, 0, Self.width, Self.height), mipmapLevel: 0
            )
            return (0..<Self.width * Self.height).map { index in
                let blue = Float(pixels[index * 4]), green = Float(pixels[index * 4 + 1])
                let red = Float(pixels[index * 4 + 2])
                return (0.2126 * red + 0.7152 * green + 0.0722 * blue) / 255
            }
        }
    }

    @Test func noSpotStaysBright() throws {
        // Ten minutes, sampled at an interval that is out of step with the glitches.
        let frames = try frames(at: stride(from: 0, to: 600, by: 1.37).map { $0 })
        var brightest: Float = 0, total: Float = 0
        for index in 0..<Self.width * Self.height {
            let average = frames.reduce(0) { $0 + $1[index] } / Float(frames.count)
            brightest = max(brightest, average)
            total += average
        }
        #expect(brightest < 0.3)
        #expect(total / Float(Self.width * Self.height) < 0.2)
        #expect(total / Float(Self.width * Self.height) > 0.02)
    }

    /// WCAG 2.3.1 allows at most three flashes per second. A flash is a pair of
    /// opposing brightness changes of 10 % or more over a sizable area.
    @Test func nothingFlashes() throws {
        let rate = 30
        let frames = try frames(at: (0..<rate * 12).map { Double($0) / Double(rate) })
        let block = 20
        var worst = 0
        for top in stride(from: 0, to: Self.height, by: block) {
            for left in stride(from: 0, to: Self.width, by: block) {
                let levels = frames.map { frame in
                    var sum: Float = 0
                    for y in top..<top + block {
                        for x in left..<left + block { sum += frame[y * Self.width + x] }
                    }
                    return sum / Float(block * block)
                }
                let swings = Self.swings(in: levels)
                for (index, start) in swings.enumerated() {
                    worst = max(worst, swings[index...].prefix { $0 < start + rate }.count)
                }
            }
        }
        #expect(worst <= 6)
    }

    @Test func swingsAreCounted() {
        #expect(Self.swings(in: [0.1, 0.4, 0.1, 0.4, 0.1]) == [1, 2, 3, 4])
        #expect(Self.swings(in: [0.1, 0.15, 0.1, 0.15]) == [])
        #expect(Self.swings(in: [0.1, 0.16, 0.22, 0.28, 0.34]).count == 1)
    }

    /// Frames at which the level completes a change of 10 % in a new direction.
    private static func swings(in levels: [Float]) -> [Int] {
        var result: [Int] = []
        var low = levels[0], high = levels[0], direction = 0
        for (index, level) in levels.enumerated() {
            low = min(low, level)
            high = max(high, level)
            if direction != 1, level - low >= 0.1 {
                result.append(index)
                direction = 1
                high = level
            } else if direction != -1, high - level >= 0.1 {
                result.append(index)
                direction = -1
                low = level
            }
            if direction == 1 { low = high } else if direction == -1 { high = low }
        }
        return result
    }
}
