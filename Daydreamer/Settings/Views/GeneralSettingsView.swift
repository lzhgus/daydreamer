import SwiftUI
import Defaults
import KeyboardShortcuts
import ServiceManagement

struct GeneralSettingsView: View {
    @Default(.launchAtLogin) var launchAtLogin
    @Default(.menuBarDisplayOption) var menuBarDisplay
    @Default(.timerDisplayStyle) var timerStyle

    var body: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        do {
                            if newValue { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                        } catch {
                            print("Failed to update login item: \(error)")
                        }
                    }
            }
            Section("Menu Bar") {
                Picker("Display", selection: $menuBarDisplay) {
                    Text("Icon only").tag(MenuBarDisplayOption.iconOnly)
                    Text("Icon and text").tag(MenuBarDisplayOption.iconAndText)
                }
                Picker("Timer style", selection: $timerStyle) {
                    Text("29m").tag(TimerDisplayStyle.shortMinutes)
                    Text("29:34").tag(TimerDisplayStyle.fullTime)
                }
            }
            Section("Keyboard Shortcuts") {
                KeyboardShortcuts.Recorder("Start / stop Daydreamer", name: .toggleDaydreamer)
                KeyboardShortcuts.Recorder("Start break now", name: .startBreakNow)
                KeyboardShortcuts.Recorder("Toggle Focus On", name: .toggleFocusOn)
                KeyboardShortcuts.Recorder("Toggle paper texture", name: .togglePaperTexture)
                KeyboardShortcuts.Recorder("Next pinned texture", name: .cyclePaperTexture)
                KeyboardShortcuts.Recorder("Toggle desk lamp", name: .toggleDeskLamp)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("General")
    }
}
