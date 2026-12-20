import SwiftUI
import AppKit
import Defaults
import EventKit

struct SmartPauseSettingsView: View {
    @Default(.smartPauseEnabled) var smartPauseEnabled
    @Default(.smartPauseGaming) var gamingEnabled
    @Default(.smartPauseMeetings) var meetingsEnabled
    @Default(.smartPauseVideo) var videoEnabled
    @Default(.smartPauseFullscreen) var fullscreenEnabled
    @Default(.smartPauseCalendar) var calendarEnabled
    @Default(.smartPauseDeepFocusApps) var deepFocusEnabled
    @Default(.deepFocusAppRules) var deepFocusRules
    @Default(.dictationAppBundleIDs) var dictationApps
    @Default(.smartPauseCooldown) var cooldown
    @Default(.idlePauseEnabled) var idlePauseEnabled
    @Default(.idleThreshold) var idleThreshold
    @Default(.idleResetThreshold) var idleResetThreshold
    @Default(.idleAskOnReturn) var askOnReturn

    @State private var calendarStatus = CalendarAccess.status

    var body: some View {
        Form {
            Section("Smart Pause") {
                Toggle("Automatically pause during high-engagement activities", isOn: $smartPauseEnabled)
            }
            if smartPauseEnabled {
                Section("Pause During") {
                    Toggle("Meetings or Calls (camera/microphone active)", isOn: $meetingsEnabled)
                    Toggle("Fullscreen Apps (gaming, presentations)", isOn: $fullscreenEnabled)
                    Toggle("Video Playback", isOn: $videoEnabled)
                    Toggle("Gaming (fullscreen games)", isOn: $gamingEnabled)
                }
                if meetingsEnabled { dictationSection }
                calendarSection
                deepFocusSection
                Section("Cooldown") {
                    Picker("Resume after activity ends", selection: $cooldown) {
                        Text("Immediately").tag(TimeInterval(0))
                        Text("5 seconds").tag(TimeInterval(5))
                        Text("10 seconds").tag(TimeInterval(10))
                        Text("30 seconds").tag(TimeInterval(30))
                        Text("1 minute").tag(TimeInterval(60))
                        Text("2 minutes").tag(TimeInterval(120))
                    }
                }
            }
            idleSection
        }
        .formStyle(.grouped)
        .navigationTitle("Smart Pause")
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            calendarStatus = CalendarAccess.status // may have changed in System Settings
        }
    }

    // MARK: - Dictation

    private var dictationSection: some View {
        Section("Dictation Apps") {
            caption("Voice typing doesn't count as a call. Wispr Flow, superwhisper, VoiceInk, MacWhisper, Aqua Voice, Spokenly, Typeless and macOS Dictation are recognized already.")
            ForEach(dictationApps, id: \.self) { bundleID in
                AppListRow(bundleID: bundleID, onRemove: { dictationApps.removeAll { $0 == bundleID } }) { EmptyView() }
            }
            AddAppMenu { bundleID, _ in
                if !dictationApps.contains(bundleID) { dictationApps.append(bundleID) }
            }
        }
    }

    // MARK: - Calendar

    private var calendarSection: some View {
        Section("Calendar Meetings") {
            Toggle("Pause during calendar events", isOn: Binding(
                get: { calendarEnabled },
                set: { $0 ? enableCalendar() : (calendarEnabled = false) }
            ))
            LabeledContent("Calendar access", value: calendarStatusText)
            if calendarStatus == .denied || calendarStatus == .writeOnly {
                Button("Open System Settings…") {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                }
            }
            caption("All-day events, events marked as free and invitations you declined are ignored.")
        }
    }

    private var calendarStatusText: String {
        switch calendarStatus {
        case .fullAccess: return "Allowed"
        case .notDetermined: return "Asked when you turn this on"
        case .restricted: return "Restricted on this Mac"
        default: return "Not allowed"
        }
    }

    /// The setting only turns on with access, so the detector starts with the calendar readable.
    private func enableCalendar() {
        Task { @MainActor in
            let granted = await CalendarAccess.request()
            calendarStatus = CalendarAccess.status
            calendarEnabled = granted
        }
    }

    // MARK: - Deep focus

    private var deepFocusSection: some View {
        Section("Deep Focus Apps") {
            Toggle("Pause while using specific apps", isOn: $deepFocusEnabled)
            if deepFocusEnabled {
                ForEach($deepFocusRules) { $rule in
                    AppListRow(bundleID: rule.bundleID, fallbackName: rule.appName, onRemove: { [id = rule.id] in
                        deepFocusRules.removeAll { $0.id == id }
                    }) {
                        Picker("Pause \(rule.appName)", selection: $rule.condition) {
                            Text("When open").tag(DeepFocusCondition.whenOpen)
                            Text("When frontmost").tag(DeepFocusCondition.whenFrontmost)
                            Text("When fullscreen").tag(DeepFocusCondition.whenFrontmostFullscreen)
                        }
                        .labelsHidden()
                        .fixedSize()
                    }
                }
                AddAppMenu { bundleID, name in
                    guard !deepFocusRules.contains(where: { $0.bundleID == bundleID }) else { return }
                    deepFocusRules.append(DeepFocusAppRule(bundleID: bundleID, appName: name))
                }
            }
        }
    }

    // MARK: - Idle

    private var idleSection: some View {
        Section("Idle Detection") {
            Toggle("Pause when I step away", isOn: $idlePauseEnabled)
            if idlePauseEnabled {
                Picker("Pause after", selection: $idleThreshold) {
                    Text("1 minute").tag(TimeInterval(60))
                    Text("2 minutes").tag(TimeInterval(120))
                    Text("5 minutes").tag(TimeInterval(300))
                    Text("10 minutes").tag(TimeInterval(600))
                }
                Picker("Count as a natural break after", selection: $idleResetThreshold) {
                    Text("3 minutes").tag(TimeInterval(180))
                    Text("5 minutes").tag(TimeInterval(300))
                    Text("10 minutes").tag(TimeInterval(600))
                    Text("15 minutes").tag(TimeInterval(900))
                    Text("30 minutes").tag(TimeInterval(1800))
                }
                Toggle("Tell me what happened when I return, with an undo button", isOn: $askOnReturn)
                caption("Shorter absences resume the timer where it stopped. An absence never counts as a break if it's shorter than your break length.")
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
