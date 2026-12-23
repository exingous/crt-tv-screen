import CRTKit
import SwiftUI

struct MenuContent: View {
    @ObservedObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(statusText)
        Toggle("Use TV as Second Screen", isOn: Binding(
            get: { model.settings.isEnabled },
            set: { model.setEnabled($0) }
        ))
        .disabled(model.television == nil && !model.settings.isEnabled)

        Divider()

        Picker("TV Connected To", selection: $model.settings.televisionKey) {
            if model.settings.televisionKey == nil {
                Text("Not Selected").tag(String?.none)
            }
            ForEach(model.displays) { display in
                Text(display.name).tag(String?.some(display.key))
            }
        }
        .disabled(model.displays.isEmpty)
        Picker("Desktop Size", selection: $model.settings.desktop) {
            ForEach(DesktopSize.allCases, id: \.self) { size in
                Text(verbatim: "\(size.width) × \(size.height)").tag(size)
            }
        }
        Picker("TV Standard", selection: $model.settings.standard) {
            Text("NTSC (480 lines, 60 Hz)").tag(VideoStandard.ntsc)
            Text("PAL (576 lines, 50 Hz)").tag(VideoStandard.pal)
        }
        Picker("Signal", selection: $model.settings.signal) {
            Text("Automatic").tag(SignalMode?.none)
            ForEach(signals, id: \.self) { signal in
                Text(verbatim: signal.label).tag(SignalMode?.some(signal))
            }
        }
        Toggle("Play Sound on TV", isOn: $model.settings.playsSoundOnTelevision)

        Divider()

        Picker("Winter Scene When Picture Is Still", selection: $model.settings.winterSceneDelay) {
            ForEach([1, 2, 5, 10], id: \.self) { minutes in
                Text("After \(minutes) min").tag(minutes)
            }
            Text("Never").tag(0)
        }
        Toggle("Dim Still Areas", isOn: $model.settings.dimsStillAreas)
        Button("Show Winter Scene Now") { model.showWinterScene() }
            .disabled(model.status != .running)

        Divider()

        Button("Calibrate…") {
            openWindow(id: CalibrationView.windowID)
            NSApp.activate(ignoringOtherApps: true)
        }
        Toggle("Open at Login", isOn: $model.opensAtLogin)
        Button("Quit CRT Screen") { model.quit() }
            .keyboardShortcut("q")
    }

    private var signals: [SignalMode] {
        SignalMode.ranked(model.television?.signals ?? [], for: model.settings.standard)
    }

    private var statusText: String {
        switch model.status {
        case .off: model.displays.isEmpty ? "No TV Connected" : "Off"
        case .waitingForTelevision: "Waiting for TV"
        case .starting: "Starting…"
        case .running: "On"
        case .failed(let message): message
        }
    }
}
