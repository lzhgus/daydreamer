import Foundation
import Combine
import CoreGraphics

/// Why the user can't currently be looking at the screen. Several can overlap
/// (closing the lid sleeps the display and the system, and may lock the session).
enum OfflineReason {
    case systemSleep
    case displaySleep
    case screenLock
}

/// Work/break countdown anchored to the wall clock: each phase stores its end date and
/// the 1 Hz timer only refreshes the display, so missed or late ticks never cause drift.
final class MainTimerService {
    /// Longest a due break may be held back by `delayWhileTyping`.
    static let maxInputDelay: TimeInterval = 60
    /// How long after its planned time a planned break may take to start before a regular one does.
    private static let plannedBreakLeeway: TimeInterval = 5

    var preBreakAdvanceSeconds: TimeInterval = 60

    /// When a planned break starts that is close enough to the given time to replace a regular one.
    var upcomingPlannedBreak: ((_ date: Date, _ workDuration: TimeInterval) -> Date?)?
    /// When the next planned break after the given time starts.
    var nextPlannedBreak: ((_ date: Date) -> Date?)?
    /// Starts a planned break that came due but had to wait, if it can start now. Returns whether there
    /// was one, in which case no regular break may start.
    var startPendingPlannedBreak: (() -> Bool)?
    /// Time away was just credited as a natural break.
    var onNaturalBreak: (() -> Void)?
    /// While set, the countdown leads up to the planned break at this time and `targetDate` equals it.
    private(set) var awaitedPlannedBreak: Date?
    /// When the regular break would be due if the planned one fell through.
    private var regularTargetDate: Date?

    private let appState: AppState
    private let eventBus: EventBus
    private var config: BreakScheduleConfig
    private let now: () -> Date
    private let isUserInputActive: () -> Bool

    private var timer: AnyCancellable?
    /// When the current work or break phase ends.
    private var targetDate: Date = .distantFuture
    private var currentBreakDuration: TimeInterval = 0
    private var pausedWorkRemaining: TimeInterval = 0
    /// After a snooze, remind closer to the break so the reminder doesn't pop right back up.
    private var snoozedAdvance: TimeInterval?

    private var offlineReasons: Set<OfflineReason> = []
    private var offlineSince: Date?
    /// A break already finished during this offline period, so it must not be counted again.
    private var breakEndedWhileOffline = false

    private struct IdlePeriod {
        let since: Date
        /// Input resumed behind the lock screen; the user is only back once it's unlocked.
        var endedWhileOffline = false
        /// State from just before sleep or lock already credited this absence as a break.
        var creditedFrom: (remaining: TimeInterval, timeSinceBreak: TimeInterval)?
    }
    private var idlePeriod: IdlePeriod?
    private var workStartedAt: Date = .distantPast

    init(
        appState: AppState,
        eventBus: EventBus,
        config: BreakScheduleConfig,
        now: @escaping () -> Date = Date.init,
        isUserInputActive: @escaping () -> Bool = MainTimerService.hasRecentInput
    ) {
        self.appState = appState
        self.eventBus = eventBus
        self.config = config
        self.now = now
        self.isUserInputActive = isUserInputActive
    }

    func updateConfig(_ config: BreakScheduleConfig) {
        self.config = config
    }

    /// Whether the timer is in the pre-break countdown phase.
    /// SmartPause should not pause during this phase — let the break happen.
    var isInPreBreakPhase: Bool {
        if case .working(let remaining) = appState.timerState {
            return remaining <= reminderAdvance
        }
        return false
    }

    var isOffline: Bool { offlineSince != nil }

    /// Whether the current countdown leads up to a planned break, which its scheduler will start.
    var isAwaitingPlannedBreak: Bool {
        awaitedPlannedBreak.map { now() < $0.addingTimeInterval(Self.plannedBreakLeeway) } ?? false
    }

    /// Locked, asleep or idle.
    var isUserAway: Bool {
        isOffline || idlePeriod != nil || [.idle, .screenLock].contains(appState.currentActivity?.type)
    }

    /// Whether the user is presumably looking at the screen: working, or paused for something
    /// they are watching or doing, but not idle, locked, asleep or on a break.
    var isUserAtScreen: Bool {
        guard !isOffline, idlePeriod == nil else { return false }
        switch appState.timerState {
        case .working, .preBreak: return true
        case .paused: return appState.currentActivity.map { $0.type != .idle && $0.type != .screenLock } ?? false
        case .stopped, .onBreak: return false
        }
    }

    func start() {
        appState.isRunning = true
        beginWork()
    }

    func stop() {
        timer?.cancel()
        timer = nil
        idlePeriod = nil
        appState.lastIdleDecision = nil
        appState.isRunning = false
        appState.activeBreakTitle = nil
        appState.timerState = .stopped
    }

    func pause(reason: PauseReason) {
        guard appState.isWorking else { return }
        let wasAwaiting = awaitedPlannedBreak != nil
        stopAwaitingPlannedBreak()
        // The regular break may be overdue by now. Leave time for its reminder after the pause.
        pausedWorkRemaining = wasAwaiting ? max(workRemaining, reminderAdvance) : workRemaining
        timer?.cancel()
        timer = nil
        appState.timerState = .paused(reason: reason)
        eventBus.send(AppEvent.paused(reason: reason))
    }

    func resume() {
        guard case .paused = appState.timerState else { return }
        targetDate = workClock.addingTimeInterval(pausedWorkRemaining)
        appState.timerState = .working(remaining: pausedWorkRemaining.rounded())
        startTimer()
        eventBus.send(AppEvent.resumed)
    }

    /// Without a custom duration, the break is as long as the schedule says.
    func startBreakNow(customDuration: TimeInterval? = nil, title: String? = nil) {
        guard !appState.isOnBreak else { return }
        idlePeriod = nil
        stopAwaitingPlannedBreak()
        appState.lastIdleDecision = nil
        appState.activeBreakTitle = title
        currentBreakDuration = customDuration ?? config.breakDuration(forCount: appState.breakCount + 1)
        targetDate = now().addingTimeInterval(currentBreakDuration)
        appState.elapsedInBreak = 0
        appState.timerState = .onBreak(remaining: currentBreakDuration)
        eventBus.send(AppEvent.breakStarted)
        startTimer()
    }

    func skipBreak() {
        guard appState.isOnBreak else { return }
        endBreak(.breakSkipped)
    }

    /// Skip the upcoming break entirely — restart the full work cycle.
    func skipPreBreak() {
        beginWork()
    }

    func postpone(by seconds: TimeInterval) {
        guard appState.isWorking else { return }
        // The break may already be overdue (delayWhileTyping), so never add to a past date.
        targetDate = max(targetDate, workClock).addingTimeInterval(seconds)
        if awaitedPlannedBreak != nil { awaitedPlannedBreak = targetDate }
        // Should the planned break be deleted, the regular one must not come before the snooze is over.
        regularTargetDate = regularTargetDate.map { max($0.addingTimeInterval(seconds), targetDate) }
        snoozedAdvance = seconds / 2
        appState.timerState = .working(remaining: remainingWork)
        eventBus.send(AppEvent.breakPostponed(by: seconds))
    }

    // MARK: - Sleep / Lock

    /// Freeze the work countdown while the user is away from the screen.
    func enterOffline(_ reason: OfflineReason) {
        offlineReasons.insert(reason)
        guard offlineSince == nil else { return }
        offlineSince = now()
        breakEndedWhileOffline = false
    }

    /// Once every offline reason has cleared, either credit the absence as a natural break
    /// or carry on with the work countdown where it left off.
    func exitOffline(_ reason: OfflineReason) {
        if reason == .screenLock {
            // Unlocking requires an awake display, so it clears everything.
            offlineReasons.removeAll()
        } else {
            offlineReasons.remove(reason)
        }
        guard offlineReasons.isEmpty, let since = offlineSince else { return }
        offlineSince = nil
        defer { if idlePeriod?.endedWhileOffline == true { finishIdle() } }
        let away = max(0, now().timeIntervalSince(since))

        switch appState.timerState {
        case .onBreak:
            tick() // breaks keep running on the wall clock; finish it now if it's over
        case .paused(reason: .officeHours):
            break // time away outside office hours isn't a break from work
        case .working, .paused, .preBreak:
            stopAwaitingPlannedBreak() // it happens by the clock, so it doesn't move with the work countdown
            if away >= config.breakDuration && !breakEndedWhileOffline {
                creditNaturalBreak()
            } else {
                targetDate.addTimeInterval(away)
            }
        case .stopped:
            break
        }
    }

    private func creditNaturalBreak() {
        idlePeriod?.creditedFrom = (workRemaining, appState.timeSinceLastBreak)
        appState.lastIdleDecision = nil
        appState.breakCount += 1
        appState.timeSinceLastBreak = 0
        if appState.isWorking {
            beginWork()
        } else {
            // Still paused (e.g. smart pause cooldown) — resume() will start a full cycle.
            pausedWorkRemaining = config.workDuration
            snoozedAdvance = nil
        }
        onNaturalBreak?()
        eventBus.send(AppEvent.naturalBreakTaken)
    }

    // MARK: - Idle

    /// The user stopped using the Mac at `since`. Safe to call repeatedly during one absence.
    func beginIdle(since: Date) {
        guard appState.isRunning, !appState.isOnBreak, !appState.isPausedForOfficeHours else { return }
        if idlePeriod != nil {
            idlePeriod?.endedWhileOffline = false
            return
        }
        // Still away from a break that has ended since: that absence is already counted.
        // The margin covers the click that started this work cycle.
        guard since > workStartedAt.addingTimeInterval(-2) else { return }
        idlePeriod = IdlePeriod(since: since)
    }

    /// Forget the current absence without deciding anything, e.g. when a video starts playing.
    func cancelIdle() {
        idlePeriod = nil
    }

    /// The user is back: count the absence as a break if it was long enough.
    func endIdle() {
        guard idlePeriod != nil else { return }
        if offlineSince != nil {
            idlePeriod?.endedWhileOffline = true
        } else {
            finishIdle()
        }
    }

    private func finishIdle() {
        guard let period = idlePeriod else { return }
        stopAwaitingPlannedBreak() // the decision is about the regular countdown
        let away = now().timeIntervalSince(period.since)
        var previous = (remaining: workRemaining, timeSinceBreak: appState.timeSinceLastBreak)
        let kind: LastIdleDecision.Kind
        if let creditedFrom = period.creditedFrom {
            previous = creditedFrom
            kind = .countedAsBreak
        } else if away >= config.naturalBreakThreshold {
            creditNaturalBreak()
            kind = .countedAsBreak
        } else {
            kind = .resumedTimer
        }
        idlePeriod = nil
        // Shorter than the idle threshold happens when a video kept the first part from counting.
        guard kind == .countedAsBreak || away >= config.idleThreshold else { return }

        let decision = LastIdleDecision(
            kind: kind, awayDuration: away,
            previousRemaining: previous.remaining, previousTimeSinceBreak: previous.timeSinceBreak,
            workDuration: config.workDuration, decidedAt: now()
        )
        appState.lastIdleDecision = decision
        eventBus.send(AppEvent.returnedFromIdle(decision))
    }

    /// Switch the last idle decision to the other outcome, as if it had been made that way:
    /// time passed since the decision still counts. Returns false once it can't be flipped.
    @discardableResult
    func flipLastIdleDecision() -> Bool {
        guard var decision = appState.lastIdleDecision, decision.canFlip(at: now()), !appState.isOnBreak else { return false }
        stopAwaitingPlannedBreak()
        let counting = decision.kind == .resumedTimer
        let sign: Double = counting ? 1 : -1
        workRemaining = max(0, workRemaining + sign * (decision.workDuration - decision.previousRemaining))
        appState.timeSinceLastBreak = max(0, appState.timeSinceLastBreak - sign * decision.previousTimeSinceBreak)
        appState.breakCount += counting ? 1 : -1
        decision.kind = counting ? .countedAsBreak : .resumedTimer
        appState.lastIdleDecision = decision
        if counting {
            snoozedAdvance = nil
            onNaturalBreak?()
            eventBus.send(AppEvent.naturalBreakTaken)
        }
        return true
    }

    /// Exact work time left, whether the countdown is running or paused.
    private(set) var workRemaining: TimeInterval {
        get {
            if case .paused = appState.timerState { return pausedWorkRemaining }
            return max(0, targetDate.timeIntervalSince(workClock))
        }
        set {
            if case .paused = appState.timerState {
                pausedWorkRemaining = newValue
            } else {
                targetDate = workClock.addingTimeInterval(newValue)
                appState.timerState = .working(remaining: newValue.rounded())
            }
        }
    }

    // MARK: - Ticking

    /// Refresh state from the clock. Called every second by the timer, and directly by tests.
    func tick() {
        if appState.isOnBreak {
            breakTick()
        } else if appState.isWorking && offlineSince == nil {
            workTick()
        }
    }

    private func workTick() {
        let isPlannedBreakPending = startPendingPlannedBreak?() ?? false
        guard appState.isWorking else { return } // it just started
        if !isPlannedBreakPending { followPlannedBreaks() }
        let remaining = remainingWork
        if remaining <= 0 && !isPlannedBreakPending && !isAwaitingPlannedBreak && !shouldDelayForInput(since: targetDate) {
            startBreakNow()
            return
        }
        appState.timerState = .working(remaining: remaining)
        eventBus.send(AppEvent.timerTick(remaining: remaining))
        if remaining <= reminderAdvance {
            eventBus.send(AppEvent.preBreakStarted(countdown: remaining))
        }
    }

    /// Count down to a planned break once it is the next one to remind about, for as long as it stays planned.
    private func followPlannedBreaks() {
        if let awaited = awaitedPlannedBreak {
            let isStillPlanned = now() < awaited
                ? nextPlannedBreak?(now()).map { abs($0.timeIntervalSince(awaited)) < 1 } ?? false
                : isAwaitingPlannedBreak
            if isStillPlanned { return }
            stopAwaitingPlannedBreak()
        }
        // Before the reminder appears, so there is only one for both breaks.
        guard let planned = plannedBreakBeforeRegularOne ?? plannedBreakReplacingRegularOne else { return }
        regularTargetDate = targetDate
        awaitedPlannedBreak = planned
        targetDate = planned
    }

    private var plannedBreakBeforeRegularOne: Date? {
        guard let planned = nextPlannedBreak?(now()), planned <= targetDate,
              planned.timeIntervalSince(now()).rounded() <= reminderAdvance else { return nil }
        return planned
    }

    private var plannedBreakReplacingRegularOne: Date? {
        remainingWork <= reminderAdvance ? upcomingPlannedBreak?(now(), config.workDuration) : nil
    }

    /// Count down to the regular break again. The next tick picks the planned one back up if it's still close.
    private func stopAwaitingPlannedBreak() {
        if let regularTargetDate { targetDate = regularTargetDate }
        regularTargetDate = nil
        awaitedPlannedBreak = nil
    }

    private func breakTick() {
        let remaining = targetDate.timeIntervalSince(now()).rounded()
        if remaining <= 0 {
            appState.elapsedInBreak = currentBreakDuration
            endBreak(.breakEnded)
        } else {
            appState.elapsedInBreak = currentBreakDuration - remaining
            appState.timerState = .onBreak(remaining: remaining)
        }
    }

    private func endBreak(_ event: AppEvent) {
        appState.breakCount += 1
        appState.activeBreakTitle = nil
        eventBus.send(event)
        if offlineSince != nil {
            offlineSince = now()
            breakEndedWhileOffline = true
        }
        beginWork()
    }

    private func beginWork() {
        snoozedAdvance = nil
        stopAwaitingPlannedBreak()
        appState.lastIdleDecision = nil
        workStartedAt = now()
        targetDate = workClock.addingTimeInterval(config.workDuration)
        appState.timerState = .working(remaining: config.workDuration)
        startTimer()
    }

    private func startTimer() {
        timer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.tick() }
    }

    /// The clock work time is measured against: frozen while offline.
    private var workClock: Date { offlineSince ?? now() }

    /// Whole seconds left. Rounded because ticks land a few ms either side of each second.
    private var remainingWork: TimeInterval {
        max(0, targetDate.timeIntervalSince(workClock).rounded())
    }

    private var reminderAdvance: TimeInterval {
        min(preBreakAdvanceSeconds, snoozedAdvance ?? .infinity)
    }

    // MARK: - Delay While Typing

    /// Whether a break due at `date` should wait a little longer for the user to finish typing.
    func shouldDelayForInput(since date: Date) -> Bool {
        config.delayWhileTyping
            && workClock.timeIntervalSince(date) < Self.maxInputDelay
            && isUserInputActive()
    }

    /// Whether a key was pressed or the mouse dragged within the last 2 seconds.
    /// Only reads event timestamps, so no Input Monitoring permission is needed.
    static func hasRecentInput() -> Bool {
        [CGEventType.keyDown, .leftMouseDragged].contains {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) < 2
        }
    }
}
