import AppKit
import Metal
import QuartzCore

/// A borderless window that covers the TV's display completely.
@MainActor
final class OutputWindow {
    let layer = CAMetalLayer()
    private let window: NSWindow

    init(screen: NSScreen, device: MTLDevice) {
        layer.device = device
        layer.pixelFormat = Renderer.pixelFormat
        layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        layer.framebufferOnly = true
        layer.isOpaque = true
        // One frame in flight and one on screen keeps the pointer responsive.
        layer.maximumDrawableCount = 2

        let view = NSView()
        view.layer = layer
        view.wantsLayer = true

        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = view
        window.backgroundColor = .black
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.ignoresMouseEvents = true
        window.isReleasedWhenClosed = false
        window.canHide = false
        window.animationBehavior = .none
        cover(screen)
        window.orderFrontRegardless()
    }

    func cover(_ screen: NSScreen) {
        window.setFrame(screen.frame, display: true)
        let scale = screen.backingScaleFactor
        layer.contentsScale = scale
        layer.drawableSize = CGSize(width: screen.frame.width * scale, height: screen.frame.height * scale)
    }

    func close() {
        window.close()
    }
}
