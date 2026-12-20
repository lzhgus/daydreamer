import SwiftUI

/// Full-width slider with its title and current value above it.
struct SettingsSlider: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var step = 0.01

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            // Snapped here because Slider's own `step` draws a tick mark for every step.
            Slider(value: Binding(get: { value }, set: { value = ($0 / step).rounded() * step }), in: range) {
                Text(title)
            }
            .labelsHidden() // an empty label would still reserve half the row
            .accessibilityValue(valueText)
        }
    }
}

extension SettingsSlider {
    init(percent title: String, value: Binding<Double>, step: Double = 0.01) {
        self.init(title: title, valueText: "\(Int((value.wrappedValue * 100).rounded()))%", value: value, step: step)
    }
}
