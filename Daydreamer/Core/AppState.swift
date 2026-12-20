import Foundation
import Combine

/// What happened when the user last returned from being idle. Can be flipped for a few minutes.
struct LastIdleDecision: Equatable {
    static let flipWindow: TimeInterval = 5 * 60

    enum Kind {
        case countedAsBreak
        case resumedTimer
    }

    var kind: Kind
    let awayDuration: TimeInterval
    /// Work time that was left before the user went idle.
    let previousRemaining: TimeInterval
    /// `timeSinceLastBreak` just before the decision.
    let previousTimeSinceBreak: TimeInterval
    /// Length of the full work cycle a counted break starts.
    let workDuration: TimeInterval
    let decidedAt: Date

    func canFlip(at date: Date) -> Bool {
        (0...Self.flipWindow).contains(date.timeIntervalSince(decidedAt))
    }
}

enum TimerState: Equatable {
    case stopped
    case working(remaining: TimeInterval)
    case preBreak(countdown: TimeInterval)
    case onBreak(remaining: TimeInterval)
    case paused(reason: PauseReason)

    static func == (lhs: TimerState, rhs: TimerState) -> Bool {
        switch (lhs, rhs) {
        case (.stopped, .stopped): return true
        case (.working(let a), .working(let b)): return a == b
        case (.preBreak(let a), .preBreak(let b)): return a == b
        case (.onBreak(let a), .onBreak(let b)): return a == b
        case (.paused, .paused): return true
        default: return false
        }
    }
}

final class AppState: ObservableObject {
    @Published var timerState: TimerState = .stopped
    @Published var breakCount: Int = 0
    /// Seconds into the current break. Drives when skipping unlocks.
    @Published var elapsedInBreak: TimeInterval = 0
    @Published var isRunning: Bool = false
    @Published var focusOnEnabled: Bool = false
    /// The currently active detected activity (top of activity stack). Drives menu bar display.
    @Published var currentActivity: DetectedActivity?
    /// Seconds since the last completed break. Updated by timer.
    @Published var timeSinceLastBreak: TimeInterval = 0
    @Published var lastIdleDecision: LastIdleDecision?
    /// Title of the planned break in progress. Nil during regular breaks.
    @Published var activeBreakTitle: String?

    var isOnBreak: Bool {
        if case .onBreak = timerState { return true }
        return false
    }

    var isPausedForOfficeHours: Bool {
        if case .paused(reason: .officeHours) = timerState { return true }
        return false
    }

    var isPausedForFocusFilter: Bool {
        if case .paused(reason: .focusFilter) = timerState { return true }
        return false
    }

    /// Paused by a schedule or Focus rather than by what the user is doing, so activities aren't monitored.
    var isSuspended: Bool { isPausedForOfficeHours || isPausedForFocusFilter }

    /// A planned break so long that even Strict mode lets the user end it.
    var isOnLongPlannedBreak: Bool {
        guard activeBreakTitle != nil, case .onBreak(let remaining) = timerState else { return false }
        return elapsedInBreak + remaining > 5 * 60
    }

    /// Call once a second.
    func countTimeSinceLastBreak() {
        if isRunning && !isSuspended { timeSinceLastBreak += 1 }
    }

    var isWorking: Bool {
        if case .working = timerState { return true }
        return false
    }
}
