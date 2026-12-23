import CRTKit
import SwiftUI

/// Adjusts the picture while the TV shows a test pattern.
struct CalibrationView: View {
    static let windowID = "calibration"

    @ObservedObject var model: AppModel

    var body: some View {
        Form {
            Section {
                Toggle("Show test pattern on the TV", isOn: $model.showsTestPattern)
            } footer: {
                Text("Move each edge until the white frame just fits on the screen and the circle is round.")
            }
            Section("Edges") {
                slider("Left", $model.settings.insets.left, in: Insets.range)
                slider("Right", $model.settings.insets.right, in: Insets.range)
                slider("Top", $model.settings.insets.top, in: Insets.range)
                slider("Bottom", $model.settings.insets.bottom, in: Insets.range)
            }
            Section("Picture") {
                slider("Flicker reduction", $model.settings.flickerReduction, in: 0...1)
                slider("Saturation", $model.settings.saturation, in: 0...1)
            }
            Button("Reset") {
                let defaults = Settings()
                model.settings.insets = defaults.insets
                model.settings.flickerReduction = defaults.flickerReduction
                model.settings.saturation = defaults.saturation
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize()
        .onAppear { model.isCalibrating = true }
        .onDisappear { model.isCalibrating = false }
    }

    private func slider(_ title: String, _ value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range)
                    .labelsHidden()
                    .accessibilityLabel(title)
                Text(value.wrappedValue, format: .percent.precision(.fractionLength(1)))
                    .monospacedDigit()
                    .frame(width: 56, alignment: .trailing)
            }
        }
    }
}
