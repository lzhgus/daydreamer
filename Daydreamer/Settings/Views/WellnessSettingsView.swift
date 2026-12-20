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
            Section(L10n.string("Nudges")) {
                Toggle(L10n.string("Enable nudges"), isOn: $nudgesEnabled)
                Text(L10n.string("Small reminders that appear while you work and never interrupt breaks, calls or videos."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if nudgesEnabled {
                Section(L10n.string("Eyes and Posture")) {
                    Toggle(L10n.string("Blink"), isOn: $blinkEnabled)
                    if blinkEnabled { intervalSlider($blinkInterval) }
                    Toggle(L10n.string("Posture"), isOn: $postureEnabled)
                    if postureEnabled { intervalSlider($postureInterval) }
                }
                customSection
                Section(L10n.string("Behavior")) {
                    Toggle(L10n.string("Start intervals over after a break"), isOn: $resetAfterBreak)
                    Toggle(L10n.string("Keep on screen until dismissed"), isOn: $holdUntilDismissed)
                    Toggle(L10n.string("Play a sound"), isOn: $soundEnabled)
                }
            }
            statsSection
        }
        .formStyle(.grouped)
        .navigationTitle(L10n.string("Wellness"))
    }

    private func intervalSlider(_ interval: Binding<TimeInterval>) -> some View {
        SettingsSlider(
            title: L10n.string("Every"), valueText: L10n.format("%lld min", Int(interval.wrappedValue / 60)),
            value: interval, range: 60...(120 * 60), step: 60
        )
    }

    // MARK: - Custom nudges

    private var customSection: some View {
        Section(L10n.string("Your Nudges")) {
            ForEach(customNudges) { nudge in
                let item = binding(for: nudge)
                DisclosureGroup {
                    TextField(L10n.string("Title"), text: item.title)
                    TextField(L10n.string("Subtitle"), text: item.subtitle)
                    Picker(L10n.string("Icon"), selection: item.symbol) {
                        ForEach(NudgeItem.symbolChoices, id: \.symbol) { Label(L10n.string($0.name), systemImage: $0.symbol).tag($0.symbol) }
                    }
                    intervalSlider(item.interval)
                    Button(L10n.string("Delete Nudge"), role: .destructive) { customNudges.removeAll { $0.id == nudge.id } }
                } label: {
                    Toggle(isOn: item.isEnabled) {
                        Label(nudge.title, systemImage: nudge.symbol)
                    }
                }
            }
            Menu(L10n.string("Add Nudge")) {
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
        Section(L10n.string("Stats")) {
            Text(L10n.string("Screen time, breaks and your Screen Score are recorded only on this Mac."))
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(L10n.string("Clear Stats…"), role: .destructive) { isConfirmingClear = true }
                .confirmationDialog(L10n.string("Delete all recorded stats?"), isPresented: $isConfirmingClear) {
                    Button(L10n.string("Delete"), role: .destructive) { StatsStore.shared.clearAllStats() }
                } message: {
                    Text(L10n.string("This can't be undone."))
                }
        }
    }
}
