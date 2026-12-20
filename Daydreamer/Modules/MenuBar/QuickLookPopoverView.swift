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
                Button(L10n.string("Settings..."), action: actions.openSettings)
                    .keyboardShortcut(",")
                Spacer()
                Button(L10n.string("Quit"), action: actions.quit)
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
                    Text(L10n.string(option.rawValue))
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
                countdown(remaining, caption: L10n.string("until your next break"))
            case .onBreak(let remaining):
                countdown(remaining, caption: L10n.string("left in this break"))
            case .paused:
                let activity = appState.currentActivity
                headline(pauseHeadline)
                if let activity {
                    Button(L10n.string("Ignore till next break")) { actions.ignoreActivity(activity.type) }
                        .buttonStyle(WarmButtonStyle())
                }
            case .stopped:
                headline(L10n.string("Daydreamer is off"))
            }
            if appState.isRunning && !appState.isOnBreak && !appState.isSuspended {
                let minutes = Int(appState.timeSinceLastBreak / 60)
                Text(minutes == 0 ? L10n.string("Less than a minute since your last break") : L10n.format("%lld min since your last break", minutes))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var pauseHeadline: String {
        if appState.isPausedForOfficeHours { return L10n.string("Outside office hours") }
        if appState.isPausedForFocusFilter { return L10n.string("Paused by Focus") }
        return appState.currentActivity?.pauseDescription ?? L10n.string("Timer paused")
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
            Text(L10n.format(
                decision.kind == .countedAsBreak ? "%@ away counted as a break" : "%@ away not counted",
                IdleReturnBanner.formatAway(decision.awayDuration)
            ))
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
            Button(L10n.string("Start Break"), action: actions.startBreak)
                .buttonStyle(WarmButtonStyle(isProminent: true))
                .disabled(appState.isOnBreak)
            Button(L10n.string("+5m"), action: actions.postpone)
                .disabled(!appState.isWorking || !budget.canSnooze)
                .help(budget.canSnooze ? L10n.string("Postpone the next break by 5 minutes") : L10n.string("Snooze limit reached"))
                .accessibilityLabel(L10n.string("Postpone 5 minutes"))
            Button(appState.isRunning ? L10n.string("Stop") : L10n.string("Start"), action: actions.toggleTimer)
                .disabled(appState.isOnBreak && !budget.canSkip)
                .help(appState.isOnBreak && !budget.canSkip ? L10n.string("Daily skip limit reached") : "")
        }
        .buttonStyle(WarmButtonStyle())
    }
}

extension DetectedActivity {
    var pauseDescription: String {
        guard let appName else { return L10n.format("Paused: %@", type.displayName) }
        switch type {
        case .meeting: return L10n.format("Paused: on a call on %@", appName)
        case .videoPlayback: return L10n.format("Paused: watching video on %@", appName)
        case .gaming: return L10n.format("Paused: playing %@", appName)
        case .calendarEvent: return L10n.format("Paused: %@", appName)
        case .deepFocusApp: return L10n.format("Paused: focusing in %@", appName)
        case .fullscreen, .idle, .screenLock: return L10n.format("Paused: %@", type.displayName)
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
            QuickLookToggle(title: L10n.string("Paper"), symbol: "doc.richtext", isOn: $paperEnabled)
            SettingsSlider(percent: L10n.string("Strength"), value: Binding(
                get: { _ = intensities; return PaperController.intensity(of: preset, for: appearance) },
                set: {
                    PaperController.setIntensity($0, of: preset, for: appearance)
                    if $0 > 0 && !paperEnabled { paperEnabled = true } // dragging switches it on
                }
            ))
            ProportionalRow {
                ForEach(pinned.isEmpty ? Array(PaperTexturePreset.allCases.prefix(paperMaxPinned)) : pinned) { option in
                    pill(option, isSelected: option == preset) { PaperController.setPreset(option, for: appearance) }
                        .onHover { paperController.hover(.texture(option, appearance), isHovering: $0) }
                }
            }
            .onDisappear { paperController.setPreview(nil) }
            QuickLookToggle(title: L10n.string("Desk Lamp"), symbol: "lamp.desk", isOn: $lampEnabled)
            if let app = paperController.frontmostApp, let id = app.bundleIdentifier, let name = app.localizedName {
                let isAllowed = PaperController.isAllowed(id, mode: filterMode, excluded: excludedApps, included: includedApps)
                Button(L10n.format(isAllowed ? "Disable Paper in %@" : "Enable Paper in %@", name)) { paperController.toggleFrontmostApp() }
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
                .padding(.horizontal, ProportionalRow.labelPadding)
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

/// Fills the width, giving each pill a share that matches its label, so a long name isn't cut off
/// while short ones next to it have room to spare.
struct ProportionalRow: Layout {
    static let spacing: CGFloat = 4
    /// On either side of each label.
    static let labelPadding: CGFloat = 5

    static func widths(ideal: [CGFloat], in width: CGFloat) -> [CGFloat] {
        let total = ideal.reduce(0, +)
        guard total > 0 else { return ideal }
        let available = max(0, width - spacing * CGFloat(ideal.count - 1))
        return ideal.map { $0 / total * available }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let ideal = sizes.map(\.width).reduce(0, +) + Self.spacing * CGFloat(max(0, sizes.count - 1))
        return CGSize(width: proposal.replacingUnspecifiedDimensions(by: CGSize(width: ideal, height: 0)).width, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        let widths = Self.widths(ideal: subviews.map { $0.sizeThatFits(.unspecified).width }, in: bounds.width)
        for (subview, width) in zip(subviews, widths) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + Self.spacing
        }
    }
}

// MARK: - Focus

private struct FocusQuickCard: View {
    @Default(.focusOnEnabled) private var isEnabled
    @Default(.focusIntensity) private var intensity

    var body: some View {
        QuickLookCard {
            QuickLookToggle(title: L10n.string("Focus On"), symbol: "eye", isOn: $isEnabled)
            SettingsSlider(percent: L10n.string("Dimming"), value: Binding(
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
