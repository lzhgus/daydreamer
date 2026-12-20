import AppIntents

// Titles, descriptions and phrases are literals because the system reads them from the built app. It looks
// up titles and descriptions in Localizable.strings itself, in the system's language for Daydreamer.

extension AppCommandError: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}

struct StartBreakIntent: AppIntent {
    static let title: LocalizedStringResource = "Start Break Now"
    static let description = IntentDescription("Starts a break right away.")

    @MainActor
    func perform() async throws -> some IntentResult {
        try AppCommandRouter.shared.startBreak()
        return .result()
    }
}

struct PostponeBreakIntent: AppIntent {
    static let title: LocalizedStringResource = "Postpone Break"
    static let description = IntentDescription("Postpones the next break, if your snooze limit allows it.")

    // The range repeats AppCommandRouter.postponeRange: App Intents metadata needs literals.
    @Parameter(title: "Minutes", default: 5, inclusiveRange: (1, 120))
    var minutes: Int

    static var parameterSummary: some ParameterSummary { Summary("Postpone break by \(\.$minutes) minutes") }

    @MainActor
    func perform() async throws -> some IntentResult {
        try AppCommandRouter.shared.postponeBreak(minutes: minutes)
        return .result()
    }
}

struct ToggleTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Start or Stop Daydreamer"
    static let description = IntentDescription("Starts Daydreamer if it is stopped, and stops it if it is running.")

    @MainActor
    func perform() async throws -> some IntentResult {
        try AppCommandRouter.shared.toggleTimer()
        return .result()
    }
}

struct TogglePaperTextureIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Paper Texture"
    static let description = IntentDescription("Turns the paper texture on or off.")

    @MainActor
    func perform() async throws -> some IntentResult {
        try AppCommandRouter.shared.togglePaper()
        return .result()
    }
}

struct CyclePaperTextureIntent: AppIntent {
    static let title: LocalizedStringResource = "Next Paper Texture"
    static let description = IntentDescription("Switches to the next paper texture.")

    @MainActor
    func perform() async throws -> some IntentResult {
        try AppCommandRouter.shared.cyclePaper()
        return .result()
    }
}

struct ToggleDeskLampIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Desk Lamp"
    static let description = IntentDescription("Turns the desk lamp on or off.")

    @MainActor
    func perform() async throws -> some IntentResult {
        try AppCommandRouter.shared.toggleDeskLamp()
        return .result()
    }
}

struct ToggleFocusDimmingIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Focus Dimming"
    static let description = IntentDescription("Turns dimming of background windows on or off.")

    @MainActor
    func perform() async throws -> some IntentResult {
        try AppCommandRouter.shared.toggleFocus()
        return .result()
    }
}

struct GetEyeHealthStatsIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Today's Eye Health Summary"
    static let description = IntentDescription("Returns today's screen time, breaks and Screen Score.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let summary = Self.summary(of: try AppCommandRouter.shared.todayStats())
        return .result(value: summary, dialog: "\(summary)")
    }

    /// E.g. "Today: 2h 5m of screen time, 4 breaks, Screen Score 87."
    static func summary(of stats: DailyStats) -> String {
        guard let score = stats.screenScore else { return L10n.string("No screen time recorded today.") }
        let breaks = L10n.format(stats.restCount == 1 ? "%lld break" : "%lld breaks", stats.restCount)
        return L10n.format(
            "Today: %@ of screen time, %@, Screen Score %lld.",
            IdleReturnBanner.formatAway(stats.activeSeconds), breaks, score
        )
    }
}

struct DaydreamerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartBreakIntent(),
            phrases: ["Start a break with \(.applicationName)", "Take a \(.applicationName) break"],
            shortTitle: "Start Break",
            systemImageName: "eye"
        )
        AppShortcut(
            intent: PostponeBreakIntent(),
            phrases: ["Postpone my \(.applicationName) break", "Snooze \(.applicationName)"],
            shortTitle: "Postpone Break",
            systemImageName: "clock.arrow.circlepath"
        )
        AppShortcut(
            intent: ToggleTimerIntent(),
            phrases: ["Start or stop \(.applicationName)", "Toggle \(.applicationName)"],
            shortTitle: "Start or Stop",
            systemImageName: "playpause"
        )
        AppShortcut(
            intent: TogglePaperTextureIntent(),
            phrases: ["Toggle \(.applicationName) paper texture"],
            shortTitle: "Toggle Paper",
            systemImageName: "doc.plaintext"
        )
        AppShortcut(
            intent: ToggleDeskLampIntent(),
            phrases: ["Toggle \(.applicationName) desk lamp"],
            shortTitle: "Toggle Desk Lamp",
            systemImageName: "lamp.desk"
        )
        AppShortcut(
            intent: ToggleFocusDimmingIntent(),
            phrases: ["Toggle \(.applicationName) focus dimming"],
            shortTitle: "Toggle Focus",
            systemImageName: "macwindow.on.rectangle"
        )
        AppShortcut(
            intent: GetEyeHealthStatsIntent(),
            phrases: ["Get my \(.applicationName) summary", "How are my eyes doing in \(.applicationName)"],
            shortTitle: "Eye Health Summary",
            systemImageName: "chart.bar"
        )
    }
}
