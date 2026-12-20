import SwiftUI
import Defaults

struct FocusOnSettingsView: View {
    @Default(.focusOnEnabled) var focusOnEnabled
    @Default(.focusIntensity) var focusIntensity
    @Default(.focusColor) var focusColor
    @Default(.focusAnimationSpeed) var animationSpeed
    @Default(.focusHighlightMode) var highlightMode
    @Default(.focusMultiMonitor) var multiMonitor
    @Default(.focusDesktopDetection) var desktopDetection

    var body: some View {
        Form {
            Section("Focus On") {
                Toggle("Enable Focus On", isOn: $focusOnEnabled)
                Text("Dims background windows so you can focus on the active one.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if focusOnEnabled {
                Section("Dimming") {
                    SettingsSlider(percent: "Intensity", value: $focusIntensity, step: 0.05)
                    SettingsSlider(
                        title: "Animation speed",
                        valueText: String(format: "%.1fs", animationSpeed),
                        value: $animationSpeed,
                        range: 0...5,
                        step: 0.1
                    )
                    HStack {
                        Text("Color")
                        Spacer()
                        TextField("Hex", text: $focusColor)
                            .frame(width: 80)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                Section("Behavior") {
                    Picker("Highlight mode", selection: $highlightMode) {
                        Text("Single window").tag(FocusHighlightMode.singleWindow)
                        Text("All windows of current app").tag(FocusHighlightMode.allAppWindows)
                    }
                    Picker("Multi-monitor", selection: $multiMonitor) {
                        Text("Independent per screen").tag(FocusMultiMonitorMode.independent)
                        Text("Primary screen only").tag(FocusMultiMonitorMode.primaryOnly)
                    }
                    Toggle("Disable dimming when desktop is clicked", isOn: $desktopDetection)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Focus On")
    }
}
