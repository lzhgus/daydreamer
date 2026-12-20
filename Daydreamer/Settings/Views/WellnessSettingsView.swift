import SwiftUI
import Defaults

struct WellnessSettingsView: View {
    @Default(.nudgesEnabled) var nudgesEnabled
    @Default(.blinkNudgeEnabled) var blinkEnabled
    @Default(.blinkNudgeInterval) var blinkInterval
    @Default(.postureNudgeEnabled) var postureEnabled
    @Default(.postureNudgeInterval) var postureInterval
    @Default(.customNudges) var customNudges
    @Default(.nudgeResetAfterBreak) var resetAfterBreak
    @Default(.nudgeHoldUntilDismissed) var holdUntilDismissed
    @Default(.nudgeSoundEnabled) var soundEnabled

    @State private var isConfirmingClear = false

    var body: some View {
        Form {
            Section("Nudges") {
                Toggle("Enable nudges", isOn: $nudgesEnabled)
                Text("Small reminders that appear while you work and never interrupt breaks, calls or videos.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if nudgesEnabled {
                Section("Eyes and Posture") {
                    Toggle("Blink", isOn: $blinkEnabled)
                    if blinkEnabled { intervalSlider($blinkInterval) }
                    Toggle("Posture", isOn: $postureEnabled)
                    if postureEnabled { intervalSlider($postureInterval) }
                }
                customSection
                Section("Behavior") {
                    Toggle("Start intervals over after a break", isOn: $resetAfterBreak)
                    Toggle("Keep on screen until dismissed", isOn: $holdUntilDismissed)
                    Toggle("Play a sound", isOn: $soundEnabled)
                }
            }
            statsSection
        }
        .formStyle(.grouped)
        .navigationTitle("Wellness")
    }

    private func intervalSlider(_ interval: Binding<TimeInterval>) -> some View {
        SettingsSlider(
            title: "Every", valueText: "\(Int(interval.wrappedValue / 60)) min",
            value: interval, range: 60...(120 * 60), step: 60
        )
    }

    // MARK: - Custom nudges

    private var customSection: some View {
        Section("Your Nudges") {
            ForEach(customNudges) { nudge in
                let item = binding(for: nudge)
                DisclosureGroup {
                    TextField("Title", text: item.title)
                    TextField("Subtitle", text: item.subtitle)
                    Picker("Icon", selection: item.symbol) {
                        ForEach(NudgeItem.symbolChoices, id: \.symbol) { Label($0.name, systemImage: $0.symbol).tag($0.symbol) }
                    }
                    intervalSlider(item.interval)
                    Button("Delete Nudge", role: .destructive) { customNudges.removeAll { $0.id == nudge.id } }
                } label: {
                    Toggle(isOn: item.isEnabled) {
                        Label(nudge.title, systemImage: nudge.symbol)
                    }
                }
            }
            Menu("Add Nudge") {
                ForEach(NudgeItem.templates) { template in
                    Button(template.title) { customNudges.append(template) }
                }
            }
            .fixedSize()
        }
    }

    /// Looked up by ID, so a field still being edited can't write to a deleted nudge.
    private func binding(for nudge: NudgeItem) -> Binding<NudgeItem> {
        Binding(
            get: { customNudges.first { $0.id == nudge.id } ?? nudge },
            set: { edited in
                guard let index = customNudges.firstIndex(where: { $0.id == nudge.id }) else { return }
                customNudges[index] = edited
            }
        )
    }

    // MARK: - Stats

    private var statsSection: some View {
        Section("Stats") {
            Text("Screen time, breaks and your Screen Score are recorded only on this Mac.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Clear Stats…", role: .destructive) { isConfirmingClear = true }
                .confirmationDialog("Delete all recorded stats?", isPresented: $isConfirmingClear) {
                    Button("Delete", role: .destructive) { StatsStore.shared.clearAllStats() }
                } message: {
                    Text("This can't be undone.")
                }
        }
    }
}
