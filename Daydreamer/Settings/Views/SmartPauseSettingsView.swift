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
    @Default(.smartIdleReadingDetection) var detectsReading

    @State private var calendarStatus = CalendarAccess.status

    var body: some View {
        Form {
            Section(L10n.string("Smart Pause")) {
                Toggle(L10n.string("Automatically pause during high-engagement activities"), isOn: $smartPauseEnabled)
            }
            if smartPauseEnabled {
                Section(L10n.string("Pause During")) {
                    Toggle(L10n.string("Meetings or Calls (camera/microphone active)"), isOn: $meetingsEnabled)
                    Toggle(L10n.string("Fullscreen Apps (gaming, presentations)"), isOn: $fullscreenEnabled)
                    Toggle(L10n.string("Video Playback"), isOn: $videoEnabled)
                    Toggle(L10n.string("Gaming (fullscreen games)"), isOn: $gamingEnabled)
                }
                if meetingsEnabled { dictationSection }
                calendarSection
                deepFocusSection
                Section(L10n.string("Cooldown")) {
                    Picker(L10n.string("Resume after activity ends"), selection: $cooldown) {
                        Text(L10n.string("Immediately")).tag(TimeInterval(0))
                        Text(L10n.duration(5)).tag(TimeInterval(5))
                        Text(L10n.duration(10)).tag(TimeInterval(10))
                        Text(L10n.duration(30)).tag(TimeInterval(30))
                        Text(L10n.duration(60)).tag(TimeInterval(60))
                        Text(L10n.duration(120)).tag(TimeInterval(120))
                    }
                }
            }
            idleSection
            Section(L10n.string("Focus Filter")) {
                caption(L10n.string("To pause or run Daydreamer while a Focus is on, add Daydreamer under System Settings → Focus → Focus Filters."))
            }
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.string("Smart Pause"))
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            calendarStatus = CalendarAccess.status // may have changed in System Settings
        }
    }

    // MARK: - Dictation

    private var dictationSection: some View {
        Section(L10n.string("Dictation Apps")) {
            caption(L10n.string("Voice typing doesn't count as a call. Wispr Flow, superwhisper, VoiceInk, MacWhisper, Aqua Voice, Spokenly, Typeless and macOS Dictation are recognized already."))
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
        Section(L10n.string("Calendar Meetings")) {
            Toggle(L10n.string("Pause during calendar events"), isOn: Binding(
                get: { calendarEnabled },
                set: { $0 ? enableCalendar() : (calendarEnabled = false) }
            ))
            LabeledContent(L10n.string("Calendar access"), value: calendarStatusText)
            if calendarStatus == .denied || calendarStatus == .writeOnly {
                Button(L10n.string("Open System Settings…")) {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
                }
            }
            caption(L10n.string("All-day events, events marked as free and invitations you declined are ignored."))
        }
    }

    private var calendarStatusText: String {
        switch calendarStatus {
        case .fullAccess: return L10n.string("Allowed")
        case .notDetermined: return L10n.string("Asked when you turn this on")
        case .restricted: return L10n.string("Restricted on this Mac")
        default: return L10n.string("Not allowed")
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
        Section(L10n.string("Deep Focus Apps")) {
            Toggle(L10n.string("Pause while using specific apps"), isOn: $deepFocusEnabled)
            if deepFocusEnabled {
                ForEach($deepFocusRules) { $rule in
                    AppListRow(bundleID: rule.bundleID, fallbackName: rule.appName, onRemove: { [id = rule.id] in
                        deepFocusRules.removeAll { $0.id == id }
                    }) {
                        Picker(L10n.format("Pause %@", rule.appName), selection: $rule.condition) {
                            Text(L10n.string("When open")).tag(DeepFocusCondition.whenOpen)
                            Text(L10n.string("When frontmost")).tag(DeepFocusCondition.whenFrontmost)
                            Text(L10n.string("When fullscreen")).tag(DeepFocusCondition.whenFrontmostFullscreen)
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
        Section(L10n.string("Idle Detection")) {
            Toggle(L10n.string("Pause when I step away"), isOn: $idlePauseEnabled)
            if idlePauseEnabled {
                Picker(L10n.string("Pause after"), selection: $idleThreshold) {
                    Text(L10n.duration(60)).tag(TimeInterval(60))
                    Text(L10n.duration(120)).tag(TimeInterval(120))
                    Text(L10n.duration(300)).tag(TimeInterval(300))
                    Text(L10n.duration(600)).tag(TimeInterval(600))
                }
                Toggle(L10n.string("Wait longer while I'm reading"), isOn: $detectsReading)
                if detectsReading {
                    caption(L10n.string("If you only scroll now and then, the pause comes up to twice as late, after 5 minutes at most."))
                }
                Picker(L10n.string("Count as a natural break after"), selection: $idleResetThreshold) {
                    Text(L10n.duration(180)).tag(TimeInterval(180))
                    Text(L10n.duration(300)).tag(TimeInterval(300))
                    Text(L10n.duration(600)).tag(TimeInterval(600))
                    Text(L10n.duration(900)).tag(TimeInterval(900))
                    Text(L10n.duration(1800)).tag(TimeInterval(1800))
                }
                Toggle(L10n.string("Tell me what happened when I return, with an undo button"), isOn: $askOnReturn)
                caption(L10n.string("Shorter absences resume the timer where it stopped. An absence never counts as a break if it's shorter than your break length."))
            }
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}
