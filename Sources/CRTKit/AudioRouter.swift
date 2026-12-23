import CoreAudio

/// Sends the system sound to the TV and puts it back afterwards.
@MainActor
final class AudioRouter {
    private var previousDevice: AudioDeviceID?
    private var televisionDevice: AudioDeviceID?

    /// Returns false when the display offers no sound output.
    @discardableResult
    func route(toDisplayNamed name: String) -> Bool {
        guard televisionDevice == nil else { return true }
        let candidates = Self.displayOutputs()
        guard let device = candidates.first(where: { Self.name(of: $0) == name }) ?? candidates.first,
              let current = Self.defaultOutput
        else { return false }
        if current != device {
            guard Self.setDefaultOutput(device) else { return false }
            previousDevice = current
        }
        televisionDevice = device
        return true
    }

    func restore() {
        // Leave the output alone if the user has picked another one meanwhile.
        if let previousDevice, Self.defaultOutput == televisionDevice {
            Self.setDefaultOutput(previousDevice)
        }
        previousDevice = nil
        televisionDevice = nil
    }

    // MARK: - Core Audio

    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static var defaultOutput: AudioDeviceID? {
        var address = address(kAudioHardwarePropertyDefaultOutputDevice)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &device) == noErr,
              device != kAudioObjectUnknown
        else { return nil }
        return device
    }

    @discardableResult
    private static func setDefaultOutput(_ device: AudioDeviceID) -> Bool {
        var address = address(kAudioHardwarePropertyDefaultOutputDevice)
        var device = device
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        return AudioObjectSetPropertyData(system, &address, 0, nil, size, &device) == noErr
    }

    /// Devices that play sound over HDMI or DisplayPort.
    private static func displayOutputs() -> [AudioDeviceID] {
        var address = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &devices) == noErr else { return [] }
        return devices.filter { device in
            let transport = transportType(of: device)
            return transport == kAudioDeviceTransportTypeHDMI || transport == kAudioDeviceTransportTypeDisplayPort
        }
    }

    private static func transportType(of device: AudioDeviceID) -> UInt32 {
        var address = address(kAudioDevicePropertyTransportType)
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(device, &address, 0, nil, &size, &transport)
        return transport
    }

    private static func name(of device: AudioDeviceID) -> String? {
        var address = address(kAudioObjectPropertyName)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }
}
