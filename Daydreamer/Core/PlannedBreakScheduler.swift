import AppKit
import Combine
import Defaults

/// Tells when the next planned break is due. Event-driven: a one-shot timer fires at the next start.
final class PlannedBreakScheduler {
    struct Occurrence: Equatable {
        let plannedBreak: PlannedBreak
        let date: Date
    }

    /// A break whose timer fires later than this was slept through.
    private static let maxLateness: TimeInterval = 60

    /// Called when a planned break should start.
    var onDue: ((PlannedBreak) -> Void)?

    private let now: () -> Date
    private let calendar: Calendar
    private let breaks: () -> [PlannedBreak]
    /// Occurrences up to here were started early, skipped or snoozed by the user.
    private var handledThrough = Date.distantPast
    private var snoozed: Occurrence?
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()

    init(
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .autoupdatingCurrent,
        breaks: @escaping () -> [PlannedBreak] = { Defaults[.plannedBreaks] }
    ) {
        self.now = now
        self.calendar = calendar
        self.breaks = breaks
    }

    func start() {
        let settings = Defaults.publisher(.plannedBreaks, options: []).map { _ in () }
        // Timers don't advance during sleep, and the clock or time zone can change under them.
        let system = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .merge(
                with: NotificationCenter.default.publisher(for: .NSSystemClockDidChange),
                NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)
            )
            .map { _ in () }
        settings.merge(with: system)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.refresh() }
            .store(in: &cancellables)
        refresh()
    }

    /// The next planned break by the schedule alone. Of several at the same time, the longest wins.
    func nextOccurrence(after date: Date) -> Occurrence? {
        breaks()
            .compactMap { item in item.nextDate(after: date, calendar: calendar).map { Occurrence(plannedBreak: item, date: $0) } }
            .min { ($0.date, -$0.plannedBreak.duration) < ($1.date, -$1.plannedBreak.duration) }
    }

    /// The planned break close enough after `date` to take the place of a regular break due then.
    func upcomingBreakAbsorbingDynamicBreak(at date: Date, workDuration: TimeInterval) -> Occurrence? {
        guard let next = upcoming(after: date) else { return nil }
        return next.date.timeIntervalSince(date) <= min(workDuration / 2, 10 * 60) ? next : nil
    }

    /// Take the next planned break off the schedule, to start or skip it early.
    @discardableResult
    func takeNext() -> PlannedBreak? {
        guard let next = upcoming(after: now()) else { return nil }
        snoozed = nil
        handledThrough = max(handledThrough, next.date)
        refresh()
        return next.plannedBreak
    }

    func snoozeNext(by seconds: TimeInterval) {
        guard let next = upcoming(after: now()) else { return }
        takeNext()
        snooze(next.plannedBreak, until: next.date.addingTimeInterval(seconds))
    }

    func snooze(_ plannedBreak: PlannedBreak, until date: Date) {
        snoozed = Occurrence(plannedBreak: plannedBreak, date: date)
        refresh()
    }

    /// Like `nextOccurrence`, but with the user's changes: started early, skipped or snoozed.
    func upcoming(after date: Date) -> Occurrence? {
        let postponed = snoozed.flatMap { snoozed in
            snoozed.date > date && breaks().contains { $0.id == snoozed.plannedBreak.id && $0.isEnabled } ? snoozed : nil
        }
        return [postponed, nextOccurrence(after: max(date, handledThrough))].compactMap { $0 }.min { $0.date < $1.date }
    }

    private func refresh() {
        timer?.invalidate()
        timer = nil
        guard !cancellables.isEmpty, let next = upcoming(after: now()) else { return } // not started, or nothing planned
        let timer = Timer(fire: next.date, interval: 0, repeats: false) { [weak self] _ in self?.fire(next) }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func fire(_ occurrence: Occurrence) {
        handledThrough = max(handledThrough, occurrence.date)
        if snoozed == occurrence { snoozed = nil } // or it would fire again if the clock is set back
        refresh()
        if now().timeIntervalSince(occurrence.date) <= Self.maxLateness { onDue?(occurrence.plannedBreak) }
    }
}

/// Decides what a due planned break does, depending on what the user is doing.
final class PlannedBreakCoordinator {
    /// How long a planned break waits for a call or video to end, or for the user to return.
    static let gracePeriod: TimeInterval = 15 * 60

    private(set) var pendingPlannedBreak: PlannedBreakScheduler.Occurrence?

    private let scheduler: PlannedBreakScheduler
    private let timerService: MainTimerService
    private let appState: AppState
    private let now: () -> Date

    init(scheduler: PlannedBreakScheduler, timerService: MainTimerService, appState: AppState, now: @escaping () -> Date = Date.init) {
        self.scheduler = scheduler
        self.timerService = timerService
        self.appState = appState
        self.now = now
        scheduler.onDue = { [weak self] in self?.breakDue($0) }
        timerService.upcomingPlannedBreak = { [weak scheduler] date, workDuration in
            scheduler?.upcomingBreakAbsorbingDynamicBreak(at: date, workDuration: workDuration)?.date
        }
        timerService.nextPlannedBreak = { [weak scheduler] in scheduler?.upcoming(after: $0)?.date }
        timerService.startPendingPlannedBreak = { [weak self] in self?.startPendingBreak() ?? false }
        timerService.onNaturalBreak = { [weak self] in self?.clearPending() }
    }

    func breakDue(_ plannedBreak: PlannedBreak) {
        switch appState.timerState {
        case .paused(reason: .officeHours), .stopped:
            clearPending()
        case .working, .preBreak, .paused, .onBreak:
            pendingPlannedBreak = .init(plannedBreak: plannedBreak, date: now())
            startPendingBreak() // right away, if nothing is in the way
        }
    }

    /// Work carries on after a pause or break: start the break that came due meanwhile, unless it's too late.
    func workResumed() { startPendingBreak() }

    /// Start the waiting break once the user is working, at the screen and not typing.
    /// Returns whether there is one, started or not.
    @discardableResult
    private func startPendingBreak() -> Bool {
        guard let pending = pendingPlannedBreak else { return false }
        guard now().timeIntervalSince(pending.date) <= Self.gracePeriod else {
            clearPending()
            return false
        }
        // Someone who stays away long enough gets a natural break instead, which clears this one.
        if appState.isWorking, !timerService.isUserAway, !timerService.shouldDelayForInput(since: pending.date) {
            clearPending()
            start(pending.plannedBreak)
        }
        return true
    }

    func clearPending() { pendingPlannedBreak = nil }

    /// Start whichever break is next: a planned one that is waiting or about to start, or else a regular one.
    func startNextBreak() {
        guard !appState.isOnBreak else { return }
        if let plannedBreak = takePending() ?? (isAwaitedBreakAhead ? scheduler.takeNext() : nil) {
            start(plannedBreak)
        } else {
            timerService.startBreakNow()
        }
    }

    /// Call before postponing the timer, so the planned break it waits for moves along.
    func snoozeAwaitedBreak(by seconds: TimeInterval) {
        if let plannedBreak = takePending() {
            scheduler.snooze(plannedBreak, until: now().addingTimeInterval(seconds))
        } else if isAwaitedBreakAhead {
            scheduler.snoozeNext(by: seconds)
        }
    }

    /// Call before skipping the upcoming break.
    func skipAwaitedBreak() {
        if takePending() == nil, isAwaitedBreakAhead { scheduler.takeNext() }
    }

    /// Once its time has come, the scheduler's next break is already a later one.
    private var isAwaitedBreakAhead: Bool { timerService.awaitedPlannedBreak.map { $0 > now() } ?? false }

    private func takePending() -> PlannedBreak? {
        defer { pendingPlannedBreak = nil }
        guard let pending = pendingPlannedBreak, now().timeIntervalSince(pending.date) <= Self.gracePeriod else { return nil }
        return pending.plannedBreak
    }

    private func start(_ plannedBreak: PlannedBreak) {
        timerService.startBreakNow(customDuration: plannedBreak.duration, title: plannedBreak.displayTitle)
    }
}
