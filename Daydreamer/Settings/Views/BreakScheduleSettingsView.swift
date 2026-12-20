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

    private let workPresets: [(String, TimeInterval)] = [
        ("10 minutes", 10 * 60),
        ("15 minutes", 15 * 60),
        ("20 minutes", 20 * 60),
        ("25 minutes", 25 * 60),
        ("30 minutes", 30 * 60),
        ("45 minutes", 45 * 60),
        ("1 hour", 60 * 60),
    ]

    private let breakPresets: [(String, TimeInterval)] = [
        ("15 seconds", 15),
        ("20 seconds", 20),
        ("30 seconds", 30),
        ("45 seconds", 45),
        ("1 minute", 60),
        ("2 minutes", 120),
    ]

    private let longBreakPresets: [(String, TimeInterval)] = [
        ("2 minutes", 2 * 60),
        ("3 minutes", 3 * 60),
        ("5 minutes", 5 * 60),
        ("10 minutes", 10 * 60),
        ("15 minutes", 15 * 60),
    ]

    var body: some View {
        Form {
            // MARK: - General
            Section("General") {
                Picker("Take a break every", selection: $workSelection) {
                    ForEach(workPresets, id: \.1) { Text($0.0).tag($0.1) }
                    Divider()
                    Text("Custom").tag(kCustom)
                }
                .onChange(of: workSelection) { _, val in
                    if val != kCustom { workDuration = val }
                }

                if workSelection == kCustom {
                    LabeledContent("Custom interval") {
                        CustomTimeFields(
                            minutes: $customWorkMin, seconds: $customWorkSec,
                            minRange: 0...180, secRange: 0...59,
                            suffix: "of focused screen time"
                        ) { syncCustomWork() }
                    }
                }

                Picker("Rest for", selection: $breakSelection) {
                    ForEach(breakPresets, id: \.1) { Text($0.0).tag($0.1) }
                    Divider()
                    Text("Custom").tag(kCustom)
                }
                .onChange(of: breakSelection) { _, val in
                    if val != kCustom { breakDuration = val }
                }

                if breakSelection == kCustom {
                    LabeledContent("Custom duration") {
                        CustomTimeFields(
                            minutes: $customBreakMin, seconds: $customBreakSec,
                            minRange: 0...30, secRange: 0...59
                        ) { syncCustomBreak() }
                    }
                }

                Toggle("Delay break while typing or dragging", isOn: $delayWhileTyping)
            }

            // MARK: - Long Breaks
            Section("Long Breaks") {
                Toggle("Enable long breaks", isOn: $longBreakEnabled)

                if longBreakEnabled {
                    Picker("Every", selection: $longBreakInterval) {
                        ForEach([2, 3, 4, 5, 6], id: \.self) {
                            Text("Every \($0) breaks").tag($0)
                        }
                    }

                    Picker("Duration", selection: $longBreakSelection) {
                        ForEach(longBreakPresets, id: \.1) { Text($0.0).tag($0.1) }
                        Divider()
                        Text("Custom").tag(kCustom)
                    }
                    .onChange(of: longBreakSelection) { _, val in
                        if val != kCustom { longBreakDuration = val }
                    }

                    if longBreakSelection == kCustom {
                        LabeledContent("Custom duration") {
                            CustomTimeFields(
                                minutes: $customLongMin, seconds: $customLongSec,
                                minRange: 0...60, secRange: 0...59
                            ) { syncCustomLong() }
                        }
                    }
                }
            }

            // MARK: - Skip Difficulty
            Section("Break Skip Difficulty") {
                Picker("Difficulty", selection: $skipDifficulty) {
                    Text("Easy — Skip freely").tag(SkipDifficulty.casual)
                    Text("Normal — Wait before skipping").tag(SkipDifficulty.balanced)
                    Text("Strict — Cannot skip").tag(SkipDifficulty.hardcore)
                }
                .pickerStyle(.radioGroup)
            }

            // MARK: - Daily Budget
            Section("Daily Budget") {
                limitPicker("Snoozes per break", selection: $maxSnoozesPerBreak, options: [1, 2, 3])
                limitPicker("Snoozes per day", selection: $dailySnoozeLimit, options: [3, 5, 10])
                limitPicker("Skipped breaks per day", selection: $dailySkipLimit, options: [1, 3, 5])
                Text("Ending a break early counts as skipping it. Daily limits reset at midnight.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // MARK: - Office Hours
            Section("Office Hours") {
                Toggle("Only run during office hours", isOn: $officeHoursEnabled)
                if officeHoursEnabled {
                    hourPicker("Start", selection: $officeHoursStartHour)
                    hourPicker(officeHoursEndHour <= officeHoursStartHour ? "End (next day)" : "End", selection: $officeHoursEndHour)
                    LabeledContent("Days") {
                        HStack(spacing: 4) {
                            ForEach(orderedWeekdays, id: \.self) { day in
                                Toggle(Calendar.current.shortWeekdaySymbols[day - 1], isOn: weekdayBinding(day))
                                    .toggleStyle(.button)
                                    .controlSize(.small)
                            }
                        }
                    }
                    Text("If you stop Daydreamer during office hours, it stays off until the next period starts.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            // MARK: - Reminder
            Section("Break Reminder") {
                Toggle("Show a reminder before a break appears", isOn: $showPreBreakReminder)
                if showPreBreakReminder {
                    Picker("Show reminder", selection: $preBreakAdvance) {
                        Text("30 seconds before").tag(TimeInterval(30))
                        Text("1 minute before").tag(TimeInterval(60))
                        Text("2 minutes before").tag(TimeInterval(120))
                    }
                    Toggle("Play a sound when the reminder appears", isOn: $playReminderSound)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Break Schedule")
        .onAppear { initSelections() }
    }

    private func limitPicker(_ title: String, selection: Binding<Int>, options: [Int]) -> some View {
        Picker(title, selection: selection) {
            Text("Unlimited").tag(0)
            ForEach(options, id: \.self) { Text("\($0)").tag($0) }
        }
    }

    private func hourPicker(_ title: String, selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
        }
    }

    /// Weekday numbers starting from the user's first day of the week.
    private var orderedWeekdays: [Int] {
        (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 }
    }

    private func weekdayBinding(_ day: Int) -> Binding<Bool> {
        Binding(
            get: { officeHoursWeekdays.contains(day) },
            set: { isOn in
                if isOn {
                    officeHoursWeekdays.append(day)
                } else if officeHoursWeekdays.count > 1 { // with no days the timer would never run
                    officeHoursWeekdays.removeAll { $0 == day }
                }
            }
        )
    }

    // MARK: - Init & Sync

    private func initSelections() {
        workSelection = workPresets.contains(where: { $0.1 == workDuration }) ? workDuration : kCustom
        breakSelection = breakPresets.contains(where: { $0.1 == breakDuration }) ? breakDuration : kCustom
        longBreakSelection = longBreakPresets.contains(where: { $0.1 == longBreakDuration }) ? longBreakDuration : kCustom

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
            Text("min")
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
            Text("sec")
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
