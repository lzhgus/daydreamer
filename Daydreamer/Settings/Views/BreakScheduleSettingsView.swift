import SwiftUI
import Defaults

private let kCustom: TimeInterval = -1

struct BreakScheduleSettingsView: View {
    @Default(.workDuration) var workDuration
    @Default(.breakDuration) var breakDuration
    @Default(.longBreakEnabled) var longBreakEnabled
    @Default(.longBreakInterval) var longBreakInterval
    @Default(.longBreakDuration) var longBreakDuration
    @Default(.delayWhileTyping) var delayWhileTyping
    @Default(.skipDifficulty) var skipDifficulty
    @Default(.showPreBreakReminder) var showPreBreakReminder
    @Default(.preBreakReminderAdvance) var preBreakAdvance
    @Default(.playReminderSound) var playReminderSound
    @Default(.preBreakEdgeGlowEnabled) var edgeGlowEnabled
    @Default(.preBreakMouseHuggerEnabled) var mouseHuggerEnabled

    @Default(.maxSnoozesPerBreak) var maxSnoozesPerBreak
    @Default(.dailySnoozeLimit) var dailySnoozeLimit
    @Default(.dailySkipLimit) var dailySkipLimit
    @Default(.officeHoursEnabled) var officeHoursEnabled
    @Default(.officeHoursStartHour) var officeHoursStartHour
    @Default(.officeHoursEndHour) var officeHoursEndHour
    @Default(.officeHoursWeekdays) var officeHoursWeekdays

    @State private var workSelection: TimeInterval = 0
    @State private var breakSelection: TimeInterval = 0
    @State private var longBreakSelection: TimeInterval = 0

    @State private var customWorkMin: Int = 20
    @State private var customWorkSec: Int = 0
    @State private var customBreakMin: Int = 0
    @State private var customBreakSec: Int = 20
    @State private var customLongMin: Int = 3
    @State private var customLongSec: Int = 0

    private let workPresets: [TimeInterval] = [10, 15, 20, 25, 30, 45, 60].map { $0 * 60 }
    private let breakPresets: [TimeInterval] = [15, 20, 30, 45, 60, 120]
    private let longBreakPresets: [TimeInterval] = [2, 3, 5, 10, 15].map { $0 * 60 }

    var body: some View {
        Form {
            // MARK: - General
            Section(L10n.string("General")) {
                Picker(L10n.string("Take a break every"), selection: $workSelection) {
                    ForEach(workPresets, id: \.self) { Text(L10n.duration($0)).tag($0) }
                    Divider()
                    Text(L10n.string("Custom")).tag(kCustom)
                }
                .onChange(of: workSelection) { _, val in
                    if val != kCustom { workDuration = val }
                }

                if workSelection == kCustom {
                    LabeledContent(L10n.string("Custom interval")) {
                        CustomTimeFields(
                            minutes: $customWorkMin, seconds: $customWorkSec,
                            minRange: 0...180, secRange: 0...59,
                            suffix: L10n.string("of focused screen time")
                        ) { syncCustomWork() }
                    }
                }

                Picker(L10n.string("Rest for"), selection: $breakSelection) {
                    ForEach(breakPresets, id: \.self) { Text(L10n.duration($0)).tag($0) }
                    Divider()
                    Text(L10n.string("Custom")).tag(kCustom)
                }
                .onChange(of: breakSelection) { _, val in
                    if val != kCustom { breakDuration = val }
                }

                if breakSelection == kCustom {
                    LabeledContent(L10n.string("Custom duration")) {
                        CustomTimeFields(
                            minutes: $customBreakMin, seconds: $customBreakSec,
                            minRange: 0...30, secRange: 0...59
                        ) { syncCustomBreak() }
                    }
                }

                Toggle(L10n.string("Delay break while typing or dragging"), isOn: $delayWhileTyping)
            }

            // MARK: - Long Breaks
            Section(L10n.string("Long Breaks")) {
                Toggle(L10n.string("Enable long breaks"), isOn: $longBreakEnabled)

                if longBreakEnabled {
                    Picker(L10n.string("Every"), selection: $longBreakInterval) {
                        ForEach([2, 3, 4, 5, 6], id: \.self) {
                            Text(L10n.format("Every %lld breaks", $0)).tag($0)
                        }
                    }

                    Picker(L10n.string("Duration"), selection: $longBreakSelection) {
                        ForEach(longBreakPresets, id: \.self) { Text(L10n.duration($0)).tag($0) }
                        Divider()
                        Text(L10n.string("Custom")).tag(kCustom)
                    }
                    .onChange(of: longBreakSelection) { _, val in
                        if val != kCustom { longBreakDuration = val }
                    }

                    if longBreakSelection == kCustom {
                        LabeledContent(L10n.string("Custom duration")) {
                            CustomTimeFields(
                                minutes: $customLongMin, seconds: $customLongSec,
                                minRange: 0...60, secRange: 0...59
                            ) { syncCustomLong() }
                        }
                    }
                }
            }

            PlannedBreaksSection()

            // MARK: - Skip Difficulty
            Section(L10n.string("Break Skip Difficulty")) {
                Picker(L10n.string("Difficulty"), selection: $skipDifficulty) {
                    Text(L10n.string("Easy — Skip freely")).tag(SkipDifficulty.casual)
                    Text(L10n.string("Normal — Wait before skipping")).tag(SkipDifficulty.balanced)
                    Text(L10n.string("Strict — Cannot skip")).tag(SkipDifficulty.hardcore)
                }
                .pickerStyle(.radioGroup)
            }

            // MARK: - Daily Budget
            Section(L10n.string("Daily Budget")) {
                limitPicker(L10n.string("Snoozes per break"), selection: $maxSnoozesPerBreak, options: [1, 2, 3])
                limitPicker(L10n.string("Snoozes per day"), selection: $dailySnoozeLimit, options: [3, 5, 10])
                limitPicker(L10n.string("Skipped breaks per day"), selection: $dailySkipLimit, options: [1, 3, 5])
                Text(L10n.string("Ending a break early counts as skipping it. Daily limits reset at midnight."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // MARK: - Office Hours
            Section(L10n.string("Office Hours")) {
                Toggle(L10n.string("Only run during office hours"), isOn: $officeHoursEnabled)
                if officeHoursEnabled {
                    hourPicker(L10n.string("Start"), selection: $officeHoursStartHour)
                    hourPicker(officeHoursEndHour <= officeHoursStartHour ? L10n.string("End (next day)") : L10n.string("End"), selection: $officeHoursEndHour)
                    LabeledContent(L10n.string("Days")) {
                        WeekdayToggles(selection: Binding(
                            get: { Set(officeHoursWeekdays) },
                            set: { officeHoursWeekdays = $0.sorted() }
                        ))
                    }
                    Text(L10n.string("If you stop Daydreamer during office hours, it stays off until the next period starts."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // MARK: - Reminder
            Section(L10n.string("Break Reminder")) {
                Toggle(L10n.string("Show a reminder before a break appears"), isOn: $showPreBreakReminder)
                if showPreBreakReminder {
                    Picker(L10n.string("Show reminder"), selection: $preBreakAdvance) {
                        Text(L10n.format("%@ before", L10n.duration(30))).tag(TimeInterval(30))
                        Text(L10n.format("%@ before", L10n.duration(60))).tag(TimeInterval(60))
                        Text(L10n.format("%@ before", L10n.duration(120))).tag(TimeInterval(120))
                    }
                    Toggle(L10n.string("Play a sound when the reminder appears"), isOn: $playReminderSound)
                    Toggle(L10n.string("Glow at the screen edges in the last seconds"), isOn: $edgeGlowEnabled)
                    Toggle(L10n.string("Show a countdown next to the pointer"), isOn: $mouseHuggerEnabled)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.string("Break Schedule"))
        .onAppear { initSelections() }
    }

    private func limitPicker(_ title: String, selection: Binding<Int>, options: [Int]) -> some View {
        Picker(title, selection: selection) {
            Text(L10n.string("Unlimited")).tag(0)
            ForEach(options, id: \.self) { Text("\($0)").tag($0) }
        }
    }

    private func hourPicker(_ title: String, selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
        }
    }

    // MARK: - Init & Sync

    private func initSelections() {
        workSelection = workPresets.contains(workDuration) ? workDuration : kCustom
        breakSelection = breakPresets.contains(breakDuration) ? breakDuration : kCustom
        longBreakSelection = longBreakPresets.contains(longBreakDuration) ? longBreakDuration : kCustom

        customWorkMin = Int(workDuration) / 60
        customWorkSec = Int(workDuration) % 60
        customBreakMin = Int(breakDuration) / 60
        customBreakSec = Int(breakDuration) % 60
        customLongMin = Int(longBreakDuration) / 60
        customLongSec = Int(longBreakDuration) % 60
    }

    private func syncCustomWork() {
        let total = TimeInterval(customWorkMin * 60 + customWorkSec)
        if total > 0 { workDuration = total }
    }

    private func syncCustomBreak() {
        let total = TimeInterval(customBreakMin * 60 + customBreakSec)
        if total > 0 { breakDuration = total }
    }

    private func syncCustomLong() {
        let total = TimeInterval(customLongMin * 60 + customLongSec)
        if total > 0 { longBreakDuration = total }
    }
}

// MARK: - Weekdays

/// Weekdays in Calendar numbering (1 = Sunday).
private enum Weekdays {
    static var symbols: [String] {
        var calendar = Calendar.current
        calendar.locale = L10n.locale
        return calendar.shortWeekdaySymbols
    }

    /// Starting from the user's first day of the week.
    static var ordered: [Int] {
        (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 }
    }

    static func summary(_ days: Set<Int>) -> String {
        if days.count == 7 { return L10n.string("Every day") }
        if days == PlannedBreak.workdays { return L10n.string("Weekdays") }
        return ordered.filter(days.contains).map { symbols[$0 - 1] }.joined(separator: " ")
    }
}

/// At least one day stays selected.
private struct WeekdayToggles: View {
    @Binding var selection: Set<Int>

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Weekdays.ordered, id: \.self) { day in
                Toggle(Weekdays.symbols[day - 1], isOn: Binding(
                    get: { selection.contains(day) },
                    set: { isOn in
                        if isOn {
                            selection.insert(day)
                        } else if selection.count > 1 {
                            selection.remove(day)
                        }
                    }
                ))
                .toggleStyle(.button)
                .controlSize(.small)
            }
        }
    }
}

// MARK: - Planned Breaks

private struct PlannedBreaksSection: View {
    private static let durations: [TimeInterval] = [5, 10, 15, 20, 30, 45, 60, 90, 120].map { $0 * 60 }

    @Default(.plannedBreaks) private var plannedBreaks

    @State private var isAdding = false
    @State private var title = ""
    @State private var time = Calendar.current.startOfDay(for: Date())
    @State private var duration: TimeInterval = 15 * 60
    @State private var weekdays = PlannedBreak.workdays

    var body: some View {
        Section(L10n.string("Planned Breaks")) {
            Text(L10n.string("Breaks at a fixed time, such as lunch. A regular break due shortly before is left out."))
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(plannedBreaks) { row($0) }
            if isAdding {
                form
            } else {
                Button(L10n.string("Add Planned Break"), action: beginAdding)
            }
        }
    }

    private func row(_ item: PlannedBreak) -> some View {
        HStack {
            Toggle(isOn: isEnabled(item)) {
                Text(item.displayTitle)
                Text([String(format: "%02d:%02d", item.hour, item.minute), Weekdays.summary(item.weekdays), L10n.duration(item.duration)]
                    .joined(separator: " · "))
            }
            Button { plannedBreaks.removeAll { $0.id == item.id } } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .accessibilityLabel(L10n.format("Remove %@", item.displayTitle))
        }
    }

    /// Looked up by ID, so it can't write to a deleted break.
    private func isEnabled(_ item: PlannedBreak) -> Binding<Bool> {
        Binding(
            get: { plannedBreaks.first { $0.id == item.id }?.isEnabled ?? false },
            set: { isOn in
                guard let index = plannedBreaks.firstIndex(where: { $0.id == item.id }) else { return }
                plannedBreaks[index].isEnabled = isOn
            }
        )
    }

    @ViewBuilder private var form: some View {
        TextField(L10n.string("Title"), text: $title, prompt: Text(L10n.string("Planned break")))
        DatePicker(L10n.string("Time"), selection: $time, displayedComponents: .hourAndMinute)
        Picker(L10n.string("Duration"), selection: $duration) {
            ForEach(Self.durations, id: \.self) { Text(L10n.duration($0)).tag($0) }
        }
        LabeledContent(L10n.string("Repeat")) { WeekdayToggles(selection: $weekdays) }
        HStack {
            Spacer()
            Button(L10n.string("Cancel")) { isAdding = false }
            Button(L10n.string("Add"), action: add)
        }
    }

    private func beginAdding() {
        title = ""
        time = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date()) ?? Date()
        duration = 15 * 60
        weekdays = PlannedBreak.workdays
        isAdding = true
    }

    private func add() {
        let start = Calendar.current.dateComponents([.hour, .minute], from: time)
        let item = PlannedBreak(title: title, hour: start.hour ?? 12, minute: start.minute ?? 0, duration: duration, weekdays: weekdays)
        plannedBreaks = (plannedBreaks + [item]).sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
        isAdding = false
    }
}

// MARK: - Custom Time Row (appended below picker when Custom is selected)

/// Min/sec text fields for use inside LabeledContent.
private struct CustomTimeFields: View {
    @Binding var minutes: Int
    @Binding var seconds: Int
    let minRange: ClosedRange<Int>
    let secRange: ClosedRange<Int>
    var suffix: String? = nil
    var onChanged: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            TextField("", value: $minutes, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 44)
                .multilineTextAlignment(.center)
                .font(.system(size: 13, design: .rounded))
                .onChange(of: minutes) { _, v in
                    minutes = v.clamped(to: minRange)
                    onChanged()
                }
            Text(L10n.string("min"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            TextField("", value: $seconds, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 44)
                .multilineTextAlignment(.center)
                .font(.system(size: 13, design: .rounded))
                .onChange(of: seconds) { _, v in
                    seconds = v.clamped(to: secRange)
                    onChanged()
                }
            Text(L10n.string("sec"))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)

            if let suffix {
                Text(suffix)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 4)
            }
        }
    }
}

private extension Int {
    func clamped(to range: ClosedRange<Int>) -> Int {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
