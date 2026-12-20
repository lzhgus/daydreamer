import Defaults
import Foundation

/// Why a command was refused. The message is shown to the user by Script Editor, Shortcuts and Siri.
enum AppCommandError: LocalizedError, Equatable {
    case notReady
    case noBreakRunning
    case skippingDisabled
    case skipNotYetAvailable
    case skipLimitReached
    case snoozeLimitReached
    case nothingToPostpone
    case invalidMinutes

    var errorDescription: String? { message }

    var message: String {
        switch self {
        case .notReady: return L10n.string("Daydreamer is still starting. Try again in a moment.")
        case .noBreakRunning: return L10n.string("There is no break to skip.")
        case .skippingDisabled: return L10n.string("Skipping breaks is turned off in Daydreamer's settings.")
        case .skipNotYetAvailable: return L10n.string("This break can't be skipped yet. Try again in a few seconds.")
        case .skipLimitReached: return L10n.string("Daily skip limit reached.")
        case .snoozeLimitReached: return L10n.string("Snooze limit reached.")
        case .nothingToPostpone: return L10n.string("Breaks can only be postponed while the work countdown is running.")
        case .invalidMinutes:
            let range = AppCommandRouter.postponeRange
            return L10n.format("Minutes must be between %lld and %lld.", range.lowerBound, range.upperBound)
        }
    }
}

/// What `get status` returns, as JSON.
struct AppStatusSnapshot: Codable, Equatable {
    /// "stopped", "working", "preBreak", "onBreak" or "paused".
    var timerState: String
    /// Left in the current work or break phase; 0 when stopped.
    var remainingSeconds: Int
    var isRunning: Bool
    var paperEnabled: Bool
    var paperPreset: String
    var deskLampEnabled: Bool
    var focusEnabled: Bool
    var todayActiveSeconds: Int
    var todayBreaks: Int
    /// nil until there is something to score today.
    var todayScreenScore: Int?

    /// Written out so that a missing score is `null` instead of a missing key.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(timerState, forKey: .timerState)
        try container.encode(remainingSeconds, forKey: .remainingSeconds)
        try container.encode(isRunning, forKey: .isRunning)
        try container.encode(paperEnabled, forKey: .paperEnabled)
        try container.encode(paperPreset, forKey: .paperPreset)
        try container.encode(deskLampEnabled, forKey: .deskLampEnabled)
        try container.encode(focusEnabled, forKey: .focusEnabled)
        try container.encode(todayActiveSeconds, forKey: .todayActiveSeconds)
        try container.encode(todayBreaks, forKey: .todayBreaks)
        try container.encode(todayScreenScore, forKey: .todayScreenScore)
    }

    func json() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(self), as: UTF8.self)
    }
}

/// The one entry point for AppleScript and Shortcuts. Decides whether a command is allowed, and says why
/// when it isn't; the backend carries it out.
@MainActor
final class AppCommandRouter {
    /// The app's state and actions, provided by `AppCoordinator`, or by fakes in tests.
    struct Backend {
        let appState: AppState
        let budget: BreakBudgetManager
        /// Skip policy of the current break.
        let skipController: () -> BreakSkipController
        /// Work time left, also while paused.
        let workRemaining: () -> TimeInterval
        let todayStats: () -> DailyStats

        let toggleTimer: () -> Void
        let startBreak: () -> Void
        /// Uses up one snooze.
        let postpone: (TimeInterval) -> Void
        /// Uses up one skip.
        let skipBreak: () -> Void
        let togglePaper: () -> Void
        let cyclePaper: () -> Void
        let toggleDeskLamp: () -> Void
        let toggleFocus: () -> Void
    }

    static let shared = AppCommandRouter()
    nonisolated static let postponeRange = 1...120

    private var backend: Backend?

    /// Until this is called, every command fails with `notReady`.
    func bind(_ backend: Backend?) { self.backend = backend }

    // MARK: - Timer

    /// Does nothing when already running.
    func startTimer() throws {
        let backend = try ready()
        if !backend.appState.isRunning { backend.toggleTimer() }
    }

    /// Does nothing when already stopped. Stopping during a break skips it, so the skip policy applies.
    func stopTimer() throws {
        let backend = try ready()
        guard backend.appState.isRunning else { return }
        if backend.appState.isOnBreak { try checkSkip(backend) }
        backend.toggleTimer()
    }

    func toggleTimer() throws {
        if try ready().appState.isRunning { try stopTimer() } else { try startTimer() }
    }

    // MARK: - Breaks

    func startBreak() throws {
        let backend = try ready()
        if !backend.appState.isOnBreak { backend.startBreak() }
    }

    func postponeBreak(minutes: Int) throws {
        let backend = try ready()
        guard Self.postponeRange.contains(minutes) else { throw AppCommandError.invalidMinutes }
        guard backend.appState.isWorking else { throw AppCommandError.nothingToPostpone }
        guard backend.budget.canSnooze else { throw AppCommandError.snoozeLimitReached }
        backend.postpone(TimeInterval(minutes * 60))
    }

    func skipBreak() throws {
        let backend = try ready()
        guard backend.appState.isOnBreak else { throw AppCommandError.noBreakRunning }
        try checkSkip(backend)
        backend.skipBreak()
    }

    private func checkSkip(_ backend: Backend) throws {
        guard backend.budget.canSkip else { throw AppCommandError.skipLimitReached }
        let controller = backend.skipController()
        guard controller.canSkip(elapsedInBreak: backend.appState.elapsedInBreak) else {
            throw controller.difficulty == .hardcore ? AppCommandError.skippingDisabled : .skipNotYetAvailable
        }
    }

    // MARK: - Screen

    func togglePaper() throws { try ready().togglePaper() }
    func cyclePaper() throws { try ready().cyclePaper() }
    func toggleDeskLamp() throws { try ready().toggleDeskLamp() }
    func toggleFocus() throws { try ready().toggleFocus() }

    // MARK: - Status

    func todayStats() throws -> DailyStats { try ready().todayStats() }

    func statusSnapshot() throws -> AppStatusSnapshot {
        let backend = try ready()
        let state: String
        let remaining: TimeInterval
        switch backend.appState.timerState {
        case .stopped: (state, remaining) = ("stopped", 0)
        case .working(let left): (state, remaining) = ("working", left)
        case .preBreak(let countdown): (state, remaining) = ("preBreak", countdown)
        case .onBreak(let left): (state, remaining) = ("onBreak", left)
        case .paused: (state, remaining) = ("paused", backend.workRemaining())
        }
        let today = backend.todayStats()
        return AppStatusSnapshot(
            timerState: state,
            remainingSeconds: Int(remaining.rounded()),
            isRunning: backend.appState.isRunning,
            paperEnabled: Defaults[.paperEnabled],
            paperPreset: PaperController.preset(for: PaperController.currentAppearance()).rawValue,
            deskLampEnabled: Defaults[.deskLampEnabled],
            focusEnabled: backend.appState.focusOnEnabled,
            todayActiveSeconds: Int(today.activeSeconds),
            todayBreaks: today.restCount,
            todayScreenScore: today.screenScore
        )
    }

    private func ready() throws -> Backend {
        guard let backend else { throw AppCommandError.notReady }
        return backend
    }
}
