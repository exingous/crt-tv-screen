import CRTKit
import SwiftUI

struct CRTScreenApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
        } label: {
            Image(systemName: model.status == .running ? "tv.fill" : "tv")
        }

        Window("Calibration", id: CalibrationView.windowID) {
            CalibrationView(model: model)
        }
        .windowResizability(.contentSize)
    }
}
