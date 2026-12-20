import Foundation

/// Decides when nudges are due. Intervals count time spent working rather than wall-clock time,
/// so nothing piles up during a break, a call or a night's sleep.
final class NudgeScheduler {
    /// Nudges due this close together are shown as one.
    static let mergeWindow: TimeInterval = 15
    /// A longer gap between ticks means the Mac was asleep, which isn't time spent working.
    static let maxTickGap: TimeInterval = 60

    var onDue: (([NudgeItem]) -> Void)?

    private let now: () -> Date
    private let items: () -> [NudgeItem]
    private let resetsAfterBreak: () -> Bool
    private var lastTick: Date?
    private var activeTime: TimeInterval = 0
    /// By nudge ID. `dueAt` is measured in `activeTime`.
    private var schedule: [String: (dueAt: TimeInterval, interval: TimeInterval)] = [:]

    init(now: @escaping () -> Date = Date.init, items: @escaping () -> [NudgeItem], resetsAfterBreak: @escaping () -> Bool) {
        self.now = now
        self.items = items
        self.resetsAfterBreak = resetsAfterBreak
    }

    /// Called about once a second. While `canShow` is false the schedule stands still.
    func tick(canShow: Bool) {
        let time = now()
        let elapsed = time.timeIntervalSince(lastTick ?? time)
        lastTick = time
        let items = items()
        updateSchedule(for: items)
        guard canShow else { return }
        if (0...Self.maxTickGap).contains(elapsed) { activeTime += elapsed }

        guard items.contains(where: { isDue($0, within: 0) }) else { return }
        let due = items.filter { isDue($0, within: Self.mergeWindow) }
        for item in due { scheduleNext(item) }
        onDue?(due)
    }

    /// The user just rested.
    func breakFinished() {
        if resetsAfterBreak() { reset() }
    }

    /// Start every interval over.
    func reset() {
        schedule.removeAll()
    }

    private func isDue(_ item: NudgeItem, within window: TimeInterval) -> Bool {
        schedule[item.id].map { $0.dueAt <= activeTime + window } ?? false
    }

    private func scheduleNext(_ item: NudgeItem) {
        schedule[item.id] = (activeTime + item.interval, item.interval)
    }

    /// Follow nudges being added, removed or given another interval.
    private func updateSchedule(for items: [NudgeItem]) {
        let ids = Set(items.map(\.id))
        schedule = schedule.filter { ids.contains($0.key) }
        for item in items where schedule[item.id]?.interval != item.interval { scheduleNext(item) }
    }
}
