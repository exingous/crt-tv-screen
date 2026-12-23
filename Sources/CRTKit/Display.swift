import AppKit
import CoreGraphics

/// A physical display attached to the Mac.
public struct Display: Identifiable, Equatable, Sendable {
    public let id: CGDirectDisplayID
    /// Stays the same across reconnections, unlike `id`.
    public let key: String
    public let name: String
    public let signals: [SignalMode]

    static let ownVendorID: UInt32 = 0x0E54

    /// External displays, excluding the virtual ones created by this app.
    @MainActor
    public static func external() -> [Display] {
        onlineIDs()
            .filter { CGDisplayIsBuiltin($0) == 0 && CGDisplayVendorNumber($0) != ownVendorID }
            .map { id in
                Display(
                    id: id,
                    key: [CGDisplayVendorNumber(id), CGDisplayModelNumber(id), CGDisplaySerialNumber(id)]
                        .map { String($0, radix: 16) }
                        .joined(separator: "-"),
                    name: NSScreen.with(id: id)?.localizedName ?? "Display \(id)",
                    signals: Array(Set(modes(of: id).map(\.signal)))
                )
            }
    }

    static func onlineIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    /// Every mode that maps one point to one pixel, including the ones that
    /// System Settings hides. Leaves out modes that macOS refuses to use for a
    /// desktop, which is the case for 480-line modes on many converters.
    static func modes(of id: CGDirectDisplayID) -> [CGDisplayMode] {
        // Value of kCGDisplayShowDuplicateLowResolutionModes.
        let options = ["kCGDisplayResolution": true] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        return modes.filter {
            $0.isUsableForDesktopGUI() && $0.pixelWidth == $0.width && $0.pixelHeight == $0.height
        }
    }

    /// Runs `changes` as one display transaction. The changes last until the
    /// app quits, so a crash can never leave the arrangement in a bad state.
    static func configure(_ changes: (CGDisplayConfigRef) -> CGError) -> Bool {
        var config: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&config) == .success, let config else { return false }
        guard changes(config) == .success else {
            CGCancelDisplayConfiguration(config)
            return false
        }
        return CGCompleteDisplayConfiguration(config, .forAppOnly) == .success
    }

    /// Switches a display to the first of its modes, in order of preference,
    /// that it accepts. Returns false if it stays in its current mode.
    @discardableResult
    static func apply(_ preference: SignalMode?, standard: VideoStandard, to id: CGDirectDisplayID) -> Bool {
        let available = modes(of: id)
        var candidates = SignalMode.ranked(available.map(\.signal), for: standard)
        if let preference, candidates.contains(preference) {
            candidates.insert(preference, at: 0)
        }
        for candidate in candidates {
            guard let mode = available.first(where: { $0.signal == candidate }) else { continue }
            if configure({ CGConfigureDisplayWithDisplayMode($0, id, mode, nil) }) { return true }
        }
        return false
    }

    /// Makes two displays independent desktops and moves `id` out of the way.
    static func seclude(_ id: CGDirectDisplayID, from virtualID: CGDirectDisplayID) -> Bool {
        let unmirrored = configure { config in
            for display in [id, virtualID] where CGDisplayIsInMirrorSet(display) != 0 {
                let result = CGConfigureDisplayMirrorOfDisplay(config, display, kCGNullDirectDisplay)
                guard result == .success else { return result }
            }
            return .success
        }
        guard unmirrored else { return false }

        let others = onlineIDs().filter { $0 != id }.map { CGDisplayBounds($0) }
        let origin = Geometry.secludedOrigin(besides: others)
        return configure { CGConfigureDisplayOrigin($0, id, Int32(origin.x), Int32(origin.y)) }
    }
}

extension CGDisplayMode {
    var signal: SignalMode {
        let interlacedFlag: UInt32 = 0x40 // kDisplayModeInterlacedFlag
        return SignalMode(
            width: pixelWidth,
            height: pixelHeight,
            refreshRate: (refreshRate * 100).rounded() / 100,
            isInterlaced: ioFlags & interlacedFlag != 0
        )
    }
}

extension NSScreen {
    static func with(id: CGDirectDisplayID) -> NSScreen? {
        screens.first {
            $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID == id
        }
    }
}
