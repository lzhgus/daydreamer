import SwiftUI
import Defaults

/// What the menu bar panel and menu can ask the app to do.
struct QuickLookActions {
    var toggleTimer: () -> Void
    var startBreak: () -> Void
    var postpone: () -> Void
    var openSettings: () -> Void
    var quit: () -> Void
    var ignoreActivity: (ActivityType) -> Void
    var flipIdleDecision: () -> Void
}

struct QuickLookPopoverView: View {
    enum Tab: String, CaseIterable {
        case now = "Now"
        case stats = "Stats"
    }

    static let width: CGFloat = 320

    let appState: AppState
    let paperController: PaperController
    let budget: BreakBudgetManager
    let stats: StatsStore
    let actions: QuickLookActions
    @State var tab = Tab.now
    @Namespace private var tabNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            tabPicker

            switch tab {
            case .now:
                // Only this section observes AppState, so its ticks don't redraw a slider mid-drag.
                QuickLookStatusSection(appState: appState, budget: budget, actions: actions)
                PaperQuickCard(paperController: paperController)
                FocusQuickCard()
            case .stats:
                QuickLookStatsView(stats: stats)
            }

            Divider()
            HStack {
                Button("Settings...", action: actions.openSettings)
                    .keyboardShortcut(",")
                Spacer()
                Button("Quit", action: actions.quit)
                    .keyboardShortcut("q")
            }
            .buttonStyle(WarmButtonStyle())
        }
        .padding(14)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .tint(DaydreamerTheme.accentAmber)
    }

    private var tabPicker: some View {
        HStack(spacing: 2) {
            ForEach(Tab.allCases, id: \.self) { option in
                Button {
                    withAnimation(reduceMotion ? nil : DaydreamerTheme.spring) { tab = option }
                } label: {
                    Text(option.rawValue)
                        .font(.system(size: 12, weight: tab == option ? .semibold : .medium))
                        .foregroundStyle(tab == option ? .primary : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background {
                            if tab == option {
                                Capsule()
                                    .fill(DaydreamerTheme.accentAmber.opacity(0.28))
                                    .overlay(Capsule().strokeBorder(DaydreamerTheme.edgeHighlight, lineWidth: DaydreamerTheme.hairline))
                                    .matchedGeometryEffect(id: "selection", in: tabNamespace)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(PlainFeedbackButtonStyle())
                .accessibilityAddTraits(tab == option ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Capsule().fill(.quaternary.opacity(0.5)))
    }
}

/// Rounded background shared by the panel's cards.
struct QuickLookCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
    }
}

// MARK: - Status

private struct QuickLookStatusSection: View {
    @ObservedObject var appState: AppState
    let budget: BreakBudgetManager
    let actions: QuickLookActions

    var body: some View {
        VStack(spacing: 10) {
            status
            if appState.isRunning, let decision = appState.lastIdleDecision, decision.canFlip(at: Date()) {
                flipBar(decision)
            }
            controls
            if let summary = budget.summary {
                Text(summary).font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var status: some View {
        VStack(spacing: 4) {
            switch appState.timerState {
            case .working(let remaining), .preBreak(let remaining):
                countdown(remaining, caption: "until your next break")
            case .onBreak(let remaining):
                countdown(remaining, caption: "left in this break")
            case .paused:
                let activity = appState.currentActivity
                headline(appState.isPausedForOfficeHours ? "Outside office hours" : activity?.pauseDescription ?? "Timer paused")
                if let activity {
                    Button("Ignore till next break") { actions.ignoreActivity(activity.type) }
                        .buttonStyle(WarmButtonStyle())
                }
            case .stopped:
                headline("Daydreamer is off")
            }
            if appState.isRunning && !appState.isOnBreak && !appState.isPausedForOfficeHours {
                let minutes = Int(appState.timeSinceLastBreak / 60)
                Text(minutes == 0 ? "Less than a minute since your last break" : "\(minutes) min since your last break")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func countdown(_ remaining: TimeInterval, caption: String) -> some View {
        VStack(spacing: 0) {
            Text(MenuBarTimerDisplay.format(remaining: remaining, style: .fullTime))
                .font(.system(size: 40, weight: .medium, design: .rounded))
                .monospacedDigit()
            Text(caption)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func headline(_ text: String) -> some View {
        Text(text)
            .font(.title3.weight(.medium))
            .multilineTextAlignment(.center)
            .padding(.vertical, 6)
    }

    private func flipBar(_ decision: LastIdleDecision) -> some View {
        HStack {
            Text(decision.kind == .countedAsBreak
                ? "\(IdleReturnBanner.formatAway(decision.awayDuration)) away counted as a break"
                : "\(IdleReturnBanner.formatAway(decision.awayDuration)) away not counted")
                .font(.caption)
            Spacer()
            Button(IdleReturnBanner.flipTitle(for: decision), action: actions.flipIdleDecision)
                .buttonStyle(WarmButtonStyle())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: DaydreamerTheme.cardRadius, style: .continuous).fill(DaydreamerTheme.accentAmber.opacity(0.16)))
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Button("Start Break", action: actions.startBreak)
                .buttonStyle(WarmButtonStyle(isProminent: true))
                .disabled(appState.isOnBreak)
            Button("+5m", action: actions.postpone)
                .disabled(!appState.isWorking || !budget.canSnooze)
                .help(budget.canSnooze ? "Postpone the next break by 5 minutes" : "Snooze limit reached")
                .accessibilityLabel("Postpone 5 minutes")
            Button(appState.isRunning ? "Stop" : "Start", action: actions.toggleTimer)
                .disabled(appState.isOnBreak && !budget.canSkip)
                .help(appState.isOnBreak && !budget.canSkip ? "Daily skip limit reached" : "")
        }
        .buttonStyle(WarmButtonStyle())
    }
}

extension DetectedActivity {
    var pauseDescription: String {
        guard let appName else { return "Paused: \(type.rawValue)" }
        switch type {
        case .meeting: return "Paused: on a call on \(appName)"
        case .videoPlayback: return "Paused: watching video on \(appName)"
        case .gaming: return "Paused: playing \(appName)"
        case .calendarEvent: return "Paused: \(appName)"
        case .deepFocusApp: return "Paused: focusing in \(appName)"
        case .fullscreen, .idle, .screenLock: return "Paused: \(type.rawValue)"
        }
    }
}

// MARK: - Paper & lamp

private struct PaperQuickCard: View {
    let paperController: PaperController

    @Default(.paperEnabled) private var paperEnabled
    @Default(.deskLampEnabled) private var lampEnabled
    @Default(.paperPinnedPresets) private var pinned
    // Read through PaperController; observed here so the card follows them.
    @Default(.paperLightPreset) private var lightPreset
    @Default(.paperDarkPreset) private var darkPreset
    @Default(.paperIntensities) private var intensities
    @Default(.paperAppFilterMode) private var filterMode
    @Default(.paperExcludedApps) private var excludedApps
    @Default(.paperIncludedApps) private var includedApps

    var body: some View {
        let appearance = PaperController.currentAppearance()
        let preset = appearance == .light ? lightPreset : darkPreset
        QuickLookCard {
            QuickLookToggle(title: "Paper", symbol: "doc.richtext", isOn: $paperEnabled)
            SettingsSlider(percent: "Strength", value: Binding(
                get: { _ = intensities; return PaperController.intensity(of: preset, for: appearance) },
                set: {
                    PaperController.setIntensity($0, of: preset, for: appearance)
                    if $0 > 0 && !paperEnabled { paperEnabled = true } // dragging switches it on
                }
            ))
            HStack(spacing: 6) {
                ForEach(pinned.isEmpty ? Array(PaperTexturePreset.allCases.prefix(paperMaxPinned)) : pinned) { option in
                    pill(option, isSelected: option == preset) { PaperController.setPreset(option, for: appearance) }
                }
            }
            QuickLookToggle(title: "Desk Lamp", symbol: "lamp.desk", isOn: $lampEnabled)
            if let app = paperController.frontmostApp, let id = app.bundleIdentifier, let name = app.localizedName {
                let isAllowed = PaperController.isAllowed(id, mode: filterMode, excluded: excludedApps, included: includedApps)
                Button("\(isAllowed ? "Disable" : "Enable") Paper in \(name)") { paperController.toggleFrontmostApp() }
                    .buttonStyle(WarmButtonStyle())
            }
        }
    }

    private func pill(_ preset: PaperTexturePreset, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(preset.name)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 6)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(Capsule().fill(isSelected ? DaydreamerTheme.accentAmber.opacity(0.32) : Color.secondary.opacity(0.12)))
                .contentShape(Capsule())
        }
        .buttonStyle(PlainFeedbackButtonStyle())
        .help(preset.subtitle)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Focus

private struct FocusQuickCard: View {
    @Default(.focusOnEnabled) private var isEnabled
    @Default(.focusIntensity) private var intensity

    var body: some View {
        QuickLookCard {
            QuickLookToggle(title: "Focus On", symbol: "eye", isOn: $isEnabled)
            SettingsSlider(percent: "Dimming", value: Binding(
                get: { intensity },
                set: {
                    intensity = $0
                    // Dragging switches it on, and all the way down switches it off.
                    if isEnabled != ($0 > 0) { isEnabled = $0 > 0 }
                }
            ))
        }
    }
}

private struct QuickLookToggle: View {
    let title: String
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Label(title, systemImage: symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}
