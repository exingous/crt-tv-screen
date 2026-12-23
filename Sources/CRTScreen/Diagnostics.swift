import CRTKit

enum Diagnostics {
    /// Prints what each converter offers, for bug reports.
    @MainActor
    static func printDisplays() {
        let displays = Display.external()
        if displays.isEmpty {
            print("No external display found.")
        }
        for display in displays {
            print("\(display.name) [\(display.key)]")
            for signal in SignalMode.ranked(display.signals, for: .ntsc) {
                print("  \(signal.label)")
            }
        }
    }
}

extension SignalMode {
    var label: String {
        let scan = isInterlaced ? "i" : ""
        let rate = refreshRate == 0 ? "" : " @ \(refreshRate.formatted()) Hz"
        return "\(width) × \(height)\(scan)\(rate)"
    }
}
