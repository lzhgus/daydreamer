import SwiftUI
import Defaults
import KeyboardShortcuts
import ServiceManagement

struct GeneralSettingsView: View {
    /// Nil in builds that don't update themselves.
    var onCheckForUpdates: (() -> Void)?
    @Default(.launchAtLogin) var launchAtLogin
    @Default(.appLanguage) var appLanguage
    @Default(.menuBarDisplayOption) var menuBarDisplay
    @Default(.timerDisplayStyle) var timerStyle

    var body: some View {
        Form {
            Section(L10n.string("Startup")) {
                Toggle(L10n.string("Launch at login"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        do {
                            if newValue { try SMAppService.mainApp.register() }
                            else { try SMAppService.mainApp.unregister() }
                        } catch {
                            print("Failed to update login item: \(error)")
                        }
                    }
                Picker(L10n.string("Language"), selection: $appLanguage) {
                    ForEach(AppLanguage.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
            }
            if let onCheckForUpdates {
                Section {
                    Button(L10n.string("Check for Updates..."), action: onCheckForUpdates)
                }
            }
            Section(L10n.string("Menu Bar")) {
                Picker(L10n.string("Display"), selection: $menuBarDisplay) {
                    Text(L10n.string("Icon only")).tag(MenuBarDisplayOption.iconOnly)
                    Text(L10n.string("Icon and text")).tag(MenuBarDisplayOption.iconAndText)
                }
                Picker(L10n.string("Timer style"), selection: $timerStyle) {
                    Text(MenuBarTimerDisplay.format(remaining: 29 * 60, style: .shortMinutes)).tag(TimerDisplayStyle.shortMinutes)
                    Text("29:34").tag(TimerDisplayStyle.fullTime)
                }
            }
            Section(L10n.string("Keyboard Shortcuts")) {
                KeyboardShortcuts.Recorder(L10n.string("Start / stop Daydreamer"), name: .toggleDaydreamer)
                KeyboardShortcuts.Recorder(L10n.string("Start break now"), name: .startBreakNow)
                KeyboardShortcuts.Recorder(L10n.string("Toggle Focus On"), name: .toggleFocusOn)
                KeyboardShortcuts.Recorder(L10n.string("Toggle paper texture"), name: .togglePaperTexture)
                KeyboardShortcuts.Recorder(L10n.string("Next pinned texture"), name: .cyclePaperTexture)
                KeyboardShortcuts.Recorder(L10n.string("Toggle desk lamp"), name: .toggleDeskLamp)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.string("General"))
    }
}
