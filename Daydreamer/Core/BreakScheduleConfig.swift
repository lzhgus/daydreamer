import Foundation

struct BreakScheduleConfig {
    var workDuration: TimeInterval = 20 * 60
    var breakDuration: TimeInterval = 20
    var longBreakEnabled: Bool = true
    var longBreakInterval: Int = 4
    var longBreakDuration: TimeInterval = 3 * 60
    var delayWhileTyping: Bool = true
    /// Being idle this long pauses the work countdown.
    var idleThreshold: TimeInterval = 2 * 60
    /// Being idle this long counts as a natural break.
    var idleResetThreshold: TimeInterval = 5 * 60

    /// An absence shorter than a regular break never counts as one.
    var naturalBreakThreshold: TimeInterval { max(idleResetThreshold, breakDuration) }

    func isLongBreak(breakCount: Int) -> Bool {
        guard longBreakEnabled, longBreakInterval > 0 else { return false }
        return breakCount > 0 && breakCount % longBreakInterval == 0
    }

    func breakDuration(forCount count: Int) -> TimeInterval {
        isLongBreak(breakCount: count) ? longBreakDuration : breakDuration
    }
}
