import Foundation
import Defaults

/// Limits on putting breaks off. 0 means unlimited.
struct BreakBudgetLimits {
    var snoozesPerBreak = 0
    var dailySnoozes = 0
    var dailySkips = 0

    static func fromSettings() -> BreakBudgetLimits {
        BreakBudgetLimits(
            snoozesPerBreak: Defaults[.maxSnoozesPerBreak],
            dailySnoozes: Defaults[.dailySnoozeLimit],
            dailySkips: Defaults[.dailySkipLimit]
        )
    }
}

/// Counts snoozes and skips against the user's limits. Daily counts survive a relaunch.
final class BreakBudgetManager {
    private struct DailyUsage: Codable, Defaults.Serializable {
        /// Start of the day the counts belong to.
        var day: Date
        var snoozes = 0
        var skips = 0
    }

    private let now: () -> Date
    private let calendar: Calendar
    private let limits: () -> BreakBudgetLimits
    private let usageKey: Defaults.Key<DailyUsage?>
    private var snoozesThisBreak = 0

    init(
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .autoupdatingCurrent,
        limits: @escaping () -> BreakBudgetLimits = BreakBudgetLimits.fromSettings,
        storage: UserDefaults = .standard
    ) {
        self.now = now
        self.calendar = calendar
        self.limits = limits
        usageKey = Defaults.Key("breakBudgetUsage", default: nil, suite: storage)
    }

    /// nil when unlimited.
    var snoozesLeft: Int? {
        let limits = limits()
        return [
            Self.left(of: limits.snoozesPerBreak, used: snoozesThisBreak),
            Self.left(of: limits.dailySnoozes, used: todaysUsage.snoozes),
        ].compactMap { $0 }.min()
    }

    /// nil when unlimited.
    var skipsLeft: Int? { Self.left(of: limits().dailySkips, used: todaysUsage.skips) }

    var canSnooze: Bool { snoozesLeft != 0 }
    var canSkip: Bool { skipsLeft != 0 }

    /// Use up one snooze. Returns false, changing nothing, when none are left.
    func useSnooze() -> Bool {
        guard canSnooze else { return false }
        snoozesThisBreak += 1
        var usage = todaysUsage
        usage.snoozes += 1
        Defaults[usageKey] = usage
        return true
    }

    /// Use up one skip. Returns false, changing nothing, when none are left.
    func useSkip() -> Bool {
        guard canSkip else { return false }
        var usage = todaysUsage
        usage.skips += 1
        Defaults[usageKey] = usage
        return true
    }

    /// The next break is a new one, so its own snooze limit starts over.
    func beginNewCycle() {
        snoozesThisBreak = 0
    }

    /// E.g. "Snooze limit reached · 1 skip left today". nil when nothing is limited.
    var summary: String? {
        let parts = [
            snoozesLeft.map { $0 == 0 ? L10n.string("Snooze limit reached") : L10n.format($0 == 1 ? "%lld snooze left" : "%lld snoozes left", $0) },
            skipsLeft.map { $0 == 0 ? L10n.string("Daily skip limit reached") : L10n.format($0 == 1 ? "%lld skip left today" : "%lld skips left today", $0) },
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var todaysUsage: DailyUsage {
        let today = calendar.startOfDay(for: now())
        if let usage = Defaults[usageKey], usage.day == today { return usage }
        return DailyUsage(day: today)
    }

    private static func left(of limit: Int, used: Int) -> Int? {
        limit > 0 ? max(0, limit - used) : nil
    }
}
