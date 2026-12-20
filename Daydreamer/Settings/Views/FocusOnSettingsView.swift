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
            Section(L10n.string("Focus On")) {
                Toggle(L10n.string("Enable Focus On"), isOn: $focusOnEnabled)
                Text(L10n.string("Dims background windows so you can focus on the active one."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if focusOnEnabled {
                Section(L10n.string("Dimming")) {
                    SettingsSlider(percent: L10n.string("Intensity"), value: $focusIntensity, step: 0.05)
                    SettingsSlider(
                        title: L10n.string("Animation speed"),
                        valueText: L10n.format("%.1fs", animationSpeed),
                        value: $animationSpeed,
                        range: 0...5,
                        step: 0.1
                    )
                    HStack {
                        Text(L10n.string("Color"))
                        Spacer()
                        TextField(L10n.string("Hex"), text: $focusColor)
                            .frame(width: 80)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                Section(L10n.string("Behavior")) {
                    Picker(L10n.string("Highlight mode"), selection: $highlightMode) {
                        Text(L10n.string("Single window")).tag(FocusHighlightMode.singleWindow)
                        Text(L10n.string("All windows of current app")).tag(FocusHighlightMode.allAppWindows)
                    }
                    Picker(L10n.string("Multi-monitor"), selection: $multiMonitor) {
                        Text(L10n.string("Independent per screen")).tag(FocusMultiMonitorMode.independent)
                        Text(L10n.string("Primary screen only")).tag(FocusMultiMonitorMode.primaryOnly)
                    }
                    Toggle(L10n.string("Disable dimming when desktop is clicked"), isOn: $desktopDetection)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.string("Focus On"))
    }
}
