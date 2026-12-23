import CoreGraphics
import CoreVideo
import Metal
import QuartzCore
import simd

/// Draws the captured desktop into the visible part of the TV signal.
///
/// Frames arrive on the capture queue while settings change on the main thread,
/// so all mutable state is guarded by a lock.
final class Renderer: @unchecked Sendable {
    struct Look: Equatable {
        var insets = Insets(all: 0)
        var flickerReduction = 0.0
        var saturation = 1.0
        var lines = VideoStandard.ntsc.lines
        var dimsStillAreas = false
    }

    struct SceneUniforms {
        var time: Float = 0
        var opacity: Float = 0
        var light: Float = 1
    }

    private struct Uniforms {
        var rect: SIMD4<Float>
        var footprint: SIMD2<Float>
        var flicker: Float
        var saturation: Float
    }

    /// Immutable once created, so it is safe to hand to the GPU's callback.
    private struct Frame: @unchecked Sendable {
        let texture: MTLTexture
        /// Keeps the surface behind `texture` from being recycled.
        let backing: CVMetalTexture?
    }

    static let pixelFormat = MTLPixelFormat.bgra8Unorm

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let scenePipeline: MTLRenderPipelineState
    private let textureCache: CVMetalTextureCache

    private let lock = NSLock()
    private var look = Look()
    private var layer: CAMetalLayer?
    private var capturedFrame: Frame?
    private var testPattern: Frame?
    private var drift = CGVector.zero

    private let noDimming: MTLTexture
    private let blockTarget: MTLTexture
    private var dimming: MTLTexture
    private var shouldRestoreStillAreas = false
    private var stillnessWatch: DispatchSourceTimer?
    /// Only touched on the animation queue.
    private var stillness = StillnessMap(now: ProcessInfo.processInfo.systemUptime)

    private let animationQueue = DispatchQueue(label: "crt-screen.animation", qos: .userInteractive)
    private var animation: DispatchSourceTimer?
    private var phase = BurnInGuard.Phase.desktop
    private var scene = SceneUniforms()

    init() throws {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else {
            throw SessionError.graphicsUnavailable
        }
        let library = try device.makeLibrary(source: shaderSource, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "pictureVertex")
        descriptor.fragmentFunction = library.makeFunction(name: "pictureFragment")
        descriptor.colorAttachments[0].pixelFormat = Self.pixelFormat

        let sceneLibrary = try device.makeLibrary(source: winterSceneShaderSource, options: nil)
        let sceneDescriptor = MTLRenderPipelineDescriptor()
        sceneDescriptor.vertexFunction = sceneLibrary.makeFunction(name: "sceneVertex")
        sceneDescriptor.fragmentFunction = sceneLibrary.makeFunction(name: "sceneFragment")
        let attachment = sceneDescriptor.colorAttachments[0]!
        attachment.pixelFormat = Self.pixelFormat
        attachment.isBlendingEnabled = true
        attachment.sourceRGBBlendFactor = .one
        attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha

        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, device, nil, &cache)
        let blockDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat, width: StillnessMap.columns, height: StillnessMap.rows, mipmapped: false
        )
        blockDescriptor.usage = .renderTarget
        guard let cache, let blockTarget = device.makeTexture(descriptor: blockDescriptor),
              let noDimming = Self.makeMask([255], width: 1, height: 1, device: device)
        else { throw SessionError.graphicsUnavailable }

        self.device = device
        self.queue = queue
        self.blockTarget = blockTarget
        self.noDimming = noDimming
        dimming = noDimming
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        scenePipeline = try device.makeRenderPipelineState(descriptor: sceneDescriptor)
        textureCache = cache
    }

    func attach(to layer: CAMetalLayer) {
        lock.withLock { self.layer = layer }
    }

    func setLook(_ look: Look) {
        lock.withLock {
            guard look != self.look else { return }
            self.look = look
            present()
        }
    }

    /// Shows a still image instead of the desktop. Pass nil to go back.
    func setTestPattern(_ image: CGImage?) {
        lock.withLock {
            testPattern = image.flatMap(makeTexture).map { Frame(texture: $0, backing: nil) }
            present()
        }
    }

    func show(_ pixelBuffer: CVPixelBuffer) {
        var texture: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(
            nil, textureCache, pixelBuffer, nil, Self.pixelFormat,
            CVPixelBufferGetWidth(pixelBuffer), CVPixelBufferGetHeight(pixelBuffer), 0, &texture
        )
        guard let texture, let metalTexture = CVMetalTextureGetTexture(texture) else { return }
        lock.withLock {
            capturedFrame = Frame(texture: metalTexture, backing: texture)
            if testPattern == nil, phase == .desktop, animation == nil { present() }
        }
    }

    func redraw() {
        lock.withLock { present() }
    }

    func setDrift(_ drift: CGVector) {
        lock.withLock {
            guard drift != self.drift else { return }
            self.drift = drift
            if animation == nil { present() }
        }
    }

    // MARK: - Still areas

    func watchForStillAreas() {
        lock.withLock {
            guard stillnessWatch == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: animationQueue)
            timer.schedule(deadline: .now(), repeating: .milliseconds(250), leeway: .milliseconds(50))
            timer.setEventHandler { [weak self] in
                self?.updateStillAreas(at: ProcessInfo.processInfo.systemUptime)
            }
            stillnessWatch = timer
            timer.resume()
        }
    }

    /// Brings back the full brightness, for when the user is looking closely.
    func restoreStillAreas() {
        lock.withLock { shouldRestoreStillAreas = true }
    }

    private func updateStillAreas(at now: TimeInterval) {
        let (frame, shouldRestore) = lock.withLock {
            // The test pattern and the scene are not the desktop's picture.
            let isActive = look.dimsStillAreas && testPattern == nil && phase == .desktop
            defer { shouldRestoreStillAreas = false }
            return (isActive ? capturedFrame : nil, shouldRestoreStillAreas || !isActive)
        }
        if shouldRestore { stillness.restore(at: now) }
        guard let frame else {
            stillness = StillnessMap(now: now)
            lock.withLock {
                guard dimming !== noDimming else { return }
                dimming = noDimming
                if animation == nil { present() }
            }
            return
        }

        guard let pixels = blocks(of: frame.texture), stillness.update(with: pixels, at: now),
              let mask = Self.makeMask(
                  stillness.mask, width: StillnessMap.columns, height: StillnessMap.rows, device: device
              )
        else { return }
        lock.withLock {
            dimming = mask
            if animation == nil { present() }
        }
    }

    /// The picture scaled down to one BGRA pixel per block.
    func blocks(of source: MTLTexture) -> [UInt8]? {
        guard let commands = queue.makeCommandBuffer() else { return nil }
        encode(source, look: Look(lines: StillnessMap.rows), into: blockTarget, using: commands)
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else { return nil }
        var pixels = [UInt8](repeating: 0, count: blockTarget.width * blockTarget.height * 4)
        blockTarget.getBytes(
            &pixels, bytesPerRow: blockTarget.width * 4,
            from: MTLRegionMake2D(0, 0, blockTarget.width, blockTarget.height), mipmapLevel: 0
        )
        return pixels
    }

    static func makeMask(_ values: [UInt8], width: Int, height: Int, device: MTLDevice) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r8Unorm, width: width, height: height, mipmapped: false
        )
        let texture = device.makeTexture(descriptor: descriptor)
        texture?.replace(
            region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: values, bytesPerRow: width
        )
        return texture
    }

    // MARK: - Winter scene

    /// Fades between the desktop, the winter scene and a dark screen.
    func setPhase(_ phase: BurnInGuard.Phase) {
        lock.withLock {
            guard phase != self.phase else { return }
            if phase == .winterScene, scene.opacity == 0 { scene = SceneUniforms() }
            self.phase = phase
            startAnimation()
        }
    }

    /// Must be called with the lock held.
    private func startAnimation() {
        guard animation == nil else { return }
        let interval = 1.0 / 60
        let timer = DispatchSource.makeTimerSource(queue: animationQueue)
        timer.schedule(deadline: .now(), repeating: interval)
        timer.setEventHandler { [weak self] in self?.advanceAnimation(by: Float(interval)) }
        animation = timer
        timer.resume()
    }

    func stop() {
        lock.withLock {
            animation?.cancel()
            animation = nil
            stillnessWatch?.cancel()
            stillnessWatch = nil
            layer = nil
        }
    }

    private func advanceAnimation(by interval: Float) {
        lock.withLock {
            guard animation != nil else { return }
            scene.time += interval
            let isFinished: Bool
            switch phase {
            case .desktop:
                scene.opacity = max(0, scene.opacity - interval / 0.5)
                isFinished = scene.opacity == 0
            case .winterScene:
                scene.opacity = min(1, scene.opacity + interval / 2)
                scene.light = min(1, scene.light + interval / 2)
                isFinished = false
            case .dark:
                scene.opacity = min(1, scene.opacity + interval / 2)
                scene.light = max(0, scene.light - interval / 5)
                isFinished = scene.light == 0 && scene.opacity == 1
            }
            present()
            if isFinished {
                animation?.cancel()
                animation = nil
            }
        }
    }

    /// Must be called with the lock held.
    private func present() {
        guard let layer, let frame = testPattern ?? capturedFrame,
              let drawable = layer.nextDrawable(), let commands = queue.makeCommandBuffer()
        else { return }
        encode(
            frame.texture, look: look, drift: testPattern == nil ? drift : .zero, scene: scene,
            dimming: testPattern == nil ? dimming : nil,
            into: drawable.texture, using: commands
        )
        commands.present(drawable)
        // Keeps the captured surface alive until the GPU has read it.
        commands.addCompletedHandler { _ in withExtendedLifetime(frame) {} }
        commands.commit()
    }

    func encode(
        _ source: MTLTexture, look: Look, drift: CGVector = .zero, scene: SceneUniforms = SceneUniforms(),
        dimming: MTLTexture? = nil, into target: MTLTexture, using commands: MTLCommandBuffer
    ) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)

        let width = Double(target.width), height = Double(target.height)
        let rect = Geometry.visibleRect(width: target.width, height: target.height, insets: look.insets)
            .offsetBy(dx: (drift.dx * width).rounded(), dy: (drift.dy * height).rounded())
        // When the signal has more lines than the TV, one TV line covers several.
        let signalLinesPerLine = max(1, height / Double(look.lines))
        var uniforms = Uniforms(
            rect: SIMD4(
                Float(rect.minX / width * 2 - 1), Float(1 - rect.minY / height * 2),
                Float(rect.maxX / width * 2 - 1), Float(1 - rect.maxY / height * 2)
            ),
            footprint: SIMD2(Float(1 / rect.width), Float(signalLinesPerLine / rect.height)),
            flicker: Float(look.flickerReduction),
            saturation: Float(look.saturation)
        )

        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.setFragmentTexture(source, index: 0)
        encoder.setFragmentTexture(dimming ?? noDimming, index: 1)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        if scene.opacity > 0 {
            var scene = scene
            encoder.setRenderPipelineState(scenePipeline)
            encoder.setFragmentBytes(&scene, length: MemoryLayout<SceneUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        encoder.endEncoding()
    }

    func makeTexture(from image: CGImage) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat, width: image.width, height: image.height, mipmapped: false
        )
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let texture = device.makeTexture(descriptor: descriptor),
              let context = CGContext(
                  data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info
              )
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let data = context.data else { return nil }
        texture.replace(
            region: MTLRegionMake2D(0, 0, image.width, image.height),
            mipmapLevel: 0, withBytes: data, bytesPerRow: context.bytesPerRow
        )
        return texture
    }
}
