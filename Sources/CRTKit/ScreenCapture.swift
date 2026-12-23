import CoreMedia
@preconcurrency import ScreenCaptureKit

/// Streams the contents of one display as pixel buffers.
final class ScreenCapture: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "crt-screen.capture", qos: .userInteractive)
    private let onFrame: @Sendable (CVPixelBuffer, _ changedShare: Double) -> Void
    private let onStop: @Sendable (Error) -> Void
    private var stream: SCStream?

    init(
        onFrame: @escaping @Sendable (CVPixelBuffer, _ changedShare: Double) -> Void,
        onStop: @escaping @Sendable (Error) -> Void
    ) {
        self.onFrame = onFrame
        self.onStop = onStop
    }

    @MainActor
    func start(displayID: CGDirectDisplayID, width: Int, height: Int, refreshRate: Double) async throws {
        let display = try await Self.shareableDisplay(displayID)
        let configuration = SCStreamConfiguration()
        configuration.width = width
        configuration.height = height
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(refreshRate))
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.colorSpaceName = CGColorSpace.sRGB
        configuration.showsCursor = true
        configuration.queueDepth = 5

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        self.stream = stream
        try await stream.startCapture()
    }

    @MainActor
    func stop() async {
        // Fails when the stream has already ended, which is just as good.
        try? await stream?.stopCapture()
        stream = nil
    }

    /// A new display takes a moment to become visible to ScreenCaptureKit.
    @MainActor
    private static func shareableDisplay(_ id: CGDirectDisplayID) async throws -> SCDisplay {
        for _ in 0..<20 {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            if let display = content.displays.first(where: { $0.displayID == id }) { return display }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw SessionError.virtualDisplayUnavailable
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        // Idle frames carry no image: the last one is still on screen.
        guard type == .screen, let pixelBuffer = sampleBuffer.imageBuffer else { return }
        onFrame(pixelBuffer, Self.changedShare(of: sampleBuffer, pixelBuffer))
    }

    /// The fraction of the picture that differs from the previous frame.
    private static func changedShare(of sampleBuffer: CMSampleBuffer, _ pixelBuffer: CVPixelBuffer) -> Double {
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
            as? [[SCStreamFrameInfo: Any]]
        guard let rects = attachments?.first?[.dirtyRects] as? [Any] else { return 1 }
        let area = rects.reduce(0.0) { sum, rect in
            let value = (rect as? NSValue)?.rectValue
                ?? CGRect(dictionaryRepresentation: rect as! CFDictionary) ?? .zero
            return sum + value.width * value.height
        }
        return area / Double(CVPixelBufferGetWidth(pixelBuffer) * CVPixelBufferGetHeight(pixelBuffer))
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onStop(error)
    }
}
