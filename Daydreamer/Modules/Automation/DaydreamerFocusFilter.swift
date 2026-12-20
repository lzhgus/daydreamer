import AppIntents
import Defaults
import Foundation

/// What Daydreamer does while a macOS Focus is on.
enum FocusFilterBehavior: String, AppEnum, Codable, Defaults.Serializable {
    case noChange
    case pause
    case run

    // Literals, like the titles in DaydreamerIntents.swift.
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Behavior"
    static let caseDisplayRepresentations: [FocusFilterBehavior: DisplayRepresentation] = [
        .noChange: "No change",
        .pause: "Pause Daydreamer",
        .run: "Run Daydreamer",
    ]

    enum Action: Equatable {
        case none
        case pause
        /// Begin a new work cycle.
        case start
        /// Carry on where the Focus filter paused the timer.
        case resume
    }

    /// What has to happen for the timer to follow this behavior.
    func action(for appState: AppState) -> Action {
        switch self {
        case .pause:
            // A break in progress may finish; this is asked again when it does.
            let canPause = appState.isRunning && !appState.isOnBreak && !appState.isPausedForOfficeHours
            return canPause && !appState.isPausedForFocusFilter ? .pause : .none
        case .run:
            if appState.isPausedForFocusFilter { return .resume }
            return !appState.isRunning || appState.isPausedForOfficeHours ? .start : .none
        case .noChange:
            return appState.isPausedForFocusFilter ? .resume : .none
        }
    }
}

/// Remembers what the current Focus asks for, and passes changes on to `AppCoordinator`.
@MainActor
final class FocusFilterCoordinator {
    static let shared = FocusFilterCoordinator()

    var onChange: ((FocusFilterBehavior) -> Void)?
    private let key: Defaults.Key<FocusFilterBehavior>

    init(suite: UserDefaults = .standard) {
        key = Defaults.Key("focusFilterBehavior", default: .noChange, suite: suite)
    }

    var currentBehavior: FocusFilterBehavior { Defaults[key] }

    func apply(_ behavior: FocusFilterBehavior) {
        Defaults[key] = behavior
        onChange?(behavior)
    }

    /// The Focus may have changed while Daydreamer wasn't running.
    func syncWithSystem() async {
        // Throws when no Focus with a Daydreamer filter is on.
        let behavior = (try? await DaydreamerFocusFilter.current)?.behavior ?? .noChange
        if behavior != currentBehavior { apply(behavior) }
    }
}

/// Listed in System Settings → Focus → Focus Filters. When the Focus ends, the system performs it again
/// with the default behavior.
struct DaydreamerFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Set Daydreamer Behavior"
    static let description: IntentDescription? = IntentDescription("Pauses or runs Daydreamer while this Focus is on.")

    @Parameter(title: "Behavior", default: .noChange)
    var behavior: FocusFilterBehavior

    var displayRepresentation: DisplayRepresentation {
        FocusFilterBehavior.caseDisplayRepresentations[behavior] ?? "Behavior"
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        FocusFilterCoordinator.shared.apply(behavior)
        return .result()
    }
}
