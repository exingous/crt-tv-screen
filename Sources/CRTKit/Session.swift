import AppKit
import CoreGraphics
import VirtualDisplay

public enum SessionError: LocalizedError, Equatable {
    case screenRecordingDenied
    case virtualDisplayUnavailable
    case televisionUnavailable
    case graphicsUnavailable

    public var errorDescription: String? {
        switch self {
        case .screenRecordingDenied:
            "Allow CRT Screen in System Settings › Privacy & Security › Screen & System Audio Recording, then reopen it."
        case .virtualDisplayUnavailable:
            "macOS could not create the desktop for the TV."
        case .televisionUnavailable:
            "The TV's display could not be configured."
        case .graphicsUnavailable:
            "Metal is not available on this Mac."
        }
    }
}

/// One running connection between a virtual 4:3 desktop and the TV.
///
/// The desktop lives on a virtual display. Its contents are captured, fitted to
/// the visible part of the tube and drawn on the display the converter is
/// plugged into.
@MainActor
public final class Session {
    /// The settings that cannot change while a session is running.
    public struct Configuration: Equatable, Sendable {
        public var television: CGDirectDisplayID
        public var desktop: DesktopSize
        public var standard: VideoStandard
        public var signal: SignalMode?

        public init(television: CGDirectDisplayID, settings: Settings) {
            self.television = television
            desktop = settings.desktop
            standard = settings.standard
            signal = settings.signal
        }
    }

    public let configuration: Configuration
    private let virtualDisplay: VirtualDisplay
    private let renderer: Renderer
    private let capture: ScreenCapture
    private let audio = AudioRouter()
    private var window: OutputWindow?
    private let pictureActivity: PictureActivity
    private var burnInGuard = BurnInGuard(delay: nil, now: ProcessInfo.processInfo.systemUptime)
    private var lastPointer = CGPoint.zero
    private var watch: Task<Void, Never>?

    /// - Parameter onStop: Called when macOS ends the capture unexpectedly.
    public init(configuration: Configuration, onStop: @escaping @MainActor (Error) -> Void) throws {
        guard let virtualDisplay = VirtualDisplay(
            name: "CRT Screen",
            vendorID: Display.ownVendorID,
            productID: UInt32(configuration.desktop.width),
            width: UInt32(configuration.desktop.width),
            height: UInt32(configuration.desktop.height),
            refreshRate: configuration.standard.refreshRate,
            hiDPI: configuration.desktop.scale == 2
        ) else { throw SessionError.virtualDisplayUnavailable }

        let renderer = try Renderer()
        let pictureActivity = PictureActivity()
        self.pictureActivity = pictureActivity
        self.configuration = configuration
        self.virtualDisplay = virtualDisplay
        self.renderer = renderer
        capture = ScreenCapture(
            onFrame: { pixelBuffer, changedShare in
                renderer.show(pixelBuffer)
                pictureActivity.note(changedShare: changedShare)
            },
            onStop: { error in Task { @MainActor in onStop(error) } }
        )
    }

    /// Asks for permission the first time it is called.
    public static func requestScreenRecordingAccess() -> Bool {
        CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
    }

    public func start(with settings: Settings) async throws {
        let television = configuration.television
        let desktop = virtualDisplay.displayID
        try await waitUntil(orThrow: .virtualDisplayUnavailable) { NSScreen.with(id: desktop) != nil }

        // The picture is scaled to any mode, so a refusal to switch is not fatal.
        Display.apply(configuration.signal, standard: configuration.standard, to: television)
        guard Display.seclude(television, from: desktop) else { throw SessionError.televisionUnavailable }

        // AppKit learns about the new arrangement a little later than we do.
        try await waitUntil(orThrow: .televisionUnavailable) {
            NSScreen.with(id: television)?.frame.size == CGDisplayBounds(television).size
        }
        guard let screen = NSScreen.with(id: television) else { throw SessionError.televisionUnavailable }

        let window = OutputWindow(screen: screen, device: renderer.device)
        self.window = window
        renderer.attach(to: window.layer)
        update(with: settings)

        try await capture.start(
            displayID: desktop,
            width: configuration.desktop.pixelWidth,
            height: configuration.desktop.pixelHeight,
            refreshRate: configuration.standard.refreshRate
        )
        renderer.watchForStillAreas()
        watch = Task { [weak self] in
            while !Task.isCancelled {
                self?.protectTube()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// Shows the winter scene until the pointer moves on the TV.
    public func showWinterScene() {
        burnInGuard.requestScene(at: ProcessInfo.processInfo.systemUptime)
        protectTube()
    }

    private func protectTube() {
        let now = ProcessInfo.processInfo.systemUptime
        if pictureActivity.takeChange() { burnInGuard.pictureChanged(at: now) }

        let pointer = NSEvent.mouseLocation
        if let screen = NSScreen.with(id: virtualDisplay.displayID), screen.frame.contains(pointer) {
            let anyInput = CGEventType(rawValue: ~0)!
            let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
            if pointer != lastPointer || idle < 0.5 {
                burnInGuard.userReturned(at: now)
                renderer.restoreStillAreas()
            }
        }
        lastPointer = pointer

        renderer.setPhase(burnInGuard.phase(at: now))
        renderer.setDrift(BurnInGuard.drift(at: now))
    }

    /// Applies the settings that can change on the fly.
    public func update(with settings: Settings) {
        renderer.setLook(Renderer.Look(
            insets: settings.insets,
            flickerReduction: settings.flickerReduction,
            saturation: settings.saturation,
            lines: configuration.standard.lines,
            dimsStillAreas: settings.dimsStillAreas
        ))
        burnInGuard.delay = settings.winterSceneDelay > 0 ? TimeInterval(settings.winterSceneDelay * 60) : nil
        burnInGuard.userReturned(at: ProcessInfo.processInfo.systemUptime)
        if settings.playsSoundOnTelevision, let screen = NSScreen.with(id: configuration.television) {
            audio.route(toDisplayNamed: screen.localizedName)
        } else {
            audio.restore()
        }
    }

    public func setTestPatternVisible(_ isVisible: Bool) {
        renderer.setTestPattern(isVisible ? TestPattern.image(for: configuration.desktop) : nil)
    }

    /// Call after the display arrangement has changed.
    public func refreshLayout() {
        guard let window, let screen = NSScreen.with(id: configuration.television) else { return }
        window.cover(screen)
        renderer.redraw()
    }

    public func stop() async {
        watch?.cancel()
        watch = nil
        await capture.stop()
        renderer.stop()
        window?.close()
        window = nil
        restoreSound()
        CGRestorePermanentDisplayConfiguration()
    }

    /// macOS undoes the display changes when the app quits, but not this one.
    public func restoreSound() {
        audio.restore()
    }

    private func waitUntil(orThrow error: SessionError, _ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw error
    }
}
