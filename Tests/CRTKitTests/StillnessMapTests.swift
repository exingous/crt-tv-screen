import CoreGraphics
import Foundation
import Metal
import Testing
@testable import CRTKit

@Suite struct StillnessMapTests {
    /// Blocks do not affect each other, so a small picture is enough.
    private static let blocks = 48
    private static let logo = 0

    /// Every block has its own gray level.
    private func picture(_ level: (Int) -> UInt8) -> [UInt8] {
        (0..<Self.blocks).flatMap { block in [level(block), level(block), level(block), 255] }
    }

    /// Four updates per second, like the app. Returns the masks along the way.
    @discardableResult
    private func run(
        _ map: inout StillnessMap, from start: Double, to end: Double, _ level: (Int, Double) -> UInt8
    ) -> [[UInt8]] {
        stride(from: start, to: end, by: 0.25).map { now in
            _ = map.update(with: picture { level($0, now) }, at: now)
            return map.mask
        }
    }

    /// A bright logo in one corner of a moving video.
    private func video(_ block: Int, _ now: Double) -> UInt8 {
        block == Self.logo ? 230 : UInt8((block * 7 + Int(now * 4) * 40) % 256)
    }

    @Test func onlyTheLogoOverAMovingVideoIsDimmed() {
        var map = StillnessMap(blocks: Self.blocks, now: 0)
        run(&map, from: 0, to: 119, video)
        #expect(map.mask.allSatisfy { $0 == 255 })
        run(&map, from: 119, to: 200, video)
        #expect(map.mask[Self.logo] == UInt8((StillnessMap.dimmedLevel * 255).rounded()))
        #expect(map.mask.dropFirst().allSatisfy { $0 == 255 })
    }

    @Test func dimmingIsTooSlowToSeeAsFlicker() {
        var map = StillnessMap(blocks: Self.blocks, now: 0)
        let masks = run(&map, from: 0, to: 300, video).map { Int($0[Self.logo]) }
        for (previous, next) in zip(masks, masks.dropFirst()) {
            #expect(next <= previous && previous - next <= 1)
        }
    }

    @Test func aChangeBringsBackFullBrightness() {
        var map = StillnessMap(blocks: Self.blocks, now: 0)
        run(&map, from: 0, to: 200, video)
        run(&map, from: 200, to: 201) { _, _ in 120 }
        #expect(map.mask[Self.logo] == 255)
    }

    @Test func theUserBringsBackFullBrightness() {
        var map = StillnessMap(blocks: Self.blocks, now: 0)
        run(&map, from: 0, to: 200, video)
        map.restore(at: 200)
        run(&map, from: 200, to: 201, video)
        #expect(map.mask[Self.logo] == 255)
    }

    @Test func compressionNoiseDoesNotCountAsMovement() {
        var map = StillnessMap(blocks: Self.blocks, now: 0)
        run(&map, from: 0, to: 200) { _, now in 200 + UInt8(Int(now * 4) % 5) }
        #expect(map.mask[Self.logo] < 185)
    }

    @Test func darkAreasAreLeftAlone() {
        var map = StillnessMap(blocks: Self.blocks, now: 0)
        run(&map, from: 0, to: 200) { _, _ in 50 }
        #expect(map.mask.allSatisfy { $0 == 255 })
    }
}

@Suite(.enabled(if: MTLCreateSystemDefaultDevice() != nil))
struct StillAreaRenderingTests {
    /// Half white, half black, split down the middle.
    private func makeSource(_ renderer: Renderer) throws -> MTLTexture {
        let context = try #require(CGContext(
            data: nil, width: 1280, height: 960, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 640, height: 960))
        let image = try #require(context.makeImage())
        return try #require(renderer.makeTexture(from: image))
    }

    @Test func blocksLineUpWithThePicture() throws {
        let renderer = try Renderer()
        let source = try makeSource(renderer)
        let blocks = try #require(renderer.blocks(of: source))
        #expect(blocks.count == StillnessMap.columns * StillnessMap.rows * 4)
        for row in [0, 50, 95] {
            #expect(blocks[(row * 128 + 10) * 4] == 255)
            #expect(blocks[(row * 128 + 117) * 4] == 0)
        }
        // An unchanged picture has to give exactly the same result every time.
        #expect(renderer.blocks(of: source) == blocks)
    }

    @Test func theMaskDimsOnlyItsOwnBlocks() throws {
        let renderer = try Renderer()
        let source = try makeSource(renderer)
        // Dim the top half.
        let values = (0..<128 * 96).map { UInt8($0 < 128 * 48 ? 178 : 255) }
        let mask = try #require(Renderer.makeMask(values, width: 128, height: 96, device: renderer.device))
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.pixelFormat, width: 640, height: 480, mipmapped: false
        )
        descriptor.usage = .renderTarget
        let target = try #require(renderer.device.makeTexture(descriptor: descriptor))
        let commands = try #require(renderer.device.makeCommandQueue()?.makeCommandBuffer())
        renderer.encode(source, look: Renderer.Look(), dimming: mask, into: target, using: commands)
        commands.commit()
        commands.waitUntilCompleted()

        func level(_ x: Int, _ y: Int) -> Int {
            var pixel = [UInt8](repeating: 0, count: 4)
            target.getBytes(&pixel, bytesPerRow: 4, from: MTLRegionMake2D(x, y, 1, 1), mipmapLevel: 0)
            return Int(pixel[1])
        }
        #expect(abs(level(100, 100) - 178) <= 1)
        #expect(level(100, 400) == 255)
        #expect(level(500, 100) == 0)
    }
}
