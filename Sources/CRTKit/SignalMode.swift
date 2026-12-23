import Foundation

/// A video mode offered by the HDMI converter.
public struct SignalMode: Codable, Hashable, Sendable {
    public var width: Int
    public var height: Int
    public var refreshRate: Double
    public var isInterlaced: Bool

    public init(width: Int, height: Int, refreshRate: Double, isInterlaced: Bool = false) {
        self.width = width
        self.height = height
        self.refreshRate = refreshRate
        self.isInterlaced = isInterlaced
    }

    /// Orders modes from most to least suitable for a standard-definition TV.
    ///
    /// The converter has to squeeze whatever it receives into 480 or 576 lines.
    /// Sending exactly that many lines avoids its low-quality vertical scaler.
    /// Failing that, the smallest mode that still has enough lines loses least.
    /// Sizes that are not video formats come last: macOS scales those to a real
    /// format on the way out, which softens the picture a second time.
    public static func ranked(_ modes: [SignalMode], for standard: VideoStandard) -> [SignalMode] {
        modes.sorted { a, b in
            a.penalties(for: standard).lexicographicallyPrecedes(b.penalties(for: standard))
        }
    }

    private var isVideoFormat: Bool {
        switch (width, height) {
        case (640, 480), (720, 480), (720, 576), (1280, 720), (1920, 1080): true
        default: false
        }
    }

    private func penalties(for standard: VideoStandard) -> [Double] {
        // Some converters report no refresh rate at all; give them a pass.
        let rateError = refreshRate == 0 ? 0 : abs(refreshRate - standard.refreshRate)
        let extraLines = height - standard.lines
        return [
            isInterlaced ? 1 : 0,
            rateError > 1.5 ? 1 : 0,
            extraLines < 0 ? 1 : 0,
            isVideoFormat ? 0 : 1,
            Double(abs(extraLines)),
            // 720 samples per line is the native width of digital SD video.
            Double(abs(width - 720)),
            rateError,
        ]
    }
}
