import XCTest
@testable import Daydreamer

final class PlannedBreakTests: XCTestCase {
    private var clock = Date()
    private var breaks: [PlannedBreak] = []
    private var isTyping = false
    private var appState: AppState!
    private var timerService: MainTimerService!
    private var scheduler: PlannedBreakScheduler!
    private var coordinator: PlannedBreakCoordinator!
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()
    private let lunch = PlannedBreak(title: "Lunch", hour: 12, duration: 30 * 60)

    override func setUp() {
        clock = march(2, 11, 50)
        breaks = [lunch]
        isTyping = false
        appState = AppState()
        timerService = MainTimerService(
            appState: appState, eventBus: EventBus(), config: BreakScheduleConfig(),
            now: { [unowned self] in self.clock }, isUserInputActive: { [unowned self] in self.isTyping }
        )
        scheduler = PlannedBreakScheduler(now: { [unowned self] in self.clock }, calendar: calendar, breaks: { [unowned self] in self.breaks })
        coordinator = PlannedBreakCoordinator(
            scheduler: scheduler, timerService: timerService, appState: appState, now: { [unowned self] in self.clock }
        )
    }

    override func tearDown() { timerService.stop() }

    /// Day 2 of March 2026 is a Monday.
    private func march(_ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute, second: second))!
    }

    private func advance(_ seconds: TimeInterval) {
        clock.addTimeInterval(seconds)
        timerService.tick()
    }

    /// Start a 20 minute work cycle that ends at 11:55, five minutes before lunch.
    private func workUntilFiveToTwelve() {
        clock = march(2, 11, 35)
        timerService.start()
    }

    // MARK: - Model

    func test_values_areClamped_alsoWhenDecoded() throws {
        let wild = PlannedBreak(hour: 30, minute: -5, duration: 5, weekdays: [0, 1, 7, 8])
        XCTAssertEqual([wild.hour, wild.minute], [23, 0])
        XCTAssertEqual(wild.duration, 60)
        XCTAssertEqual(wild.weekdays, [1, 7])
        XCTAssertEqual(PlannedBreak(hour: 1, duration: 99_999).duration, 7200)
        XCTAssertEqual(try JSONDecoder().decode(PlannedBreak.self, from: JSONEncoder().encode(lunch)), lunch)

        let json = #"{"id":"\#(UUID().uuidString)","title":"","hour":99,"minute":99,"duration":1,"weekdays":[9],"isEnabled":true}"#
        let decoded = try JSONDecoder().decode(PlannedBreak.self, from: Data(json.utf8))
        XCTAssertEqual([decoded.hour, decoded.minute, Int(decoded.duration)], [23, 59, 60])
        XCTAssertTrue(decoded.weekdays.isEmpty)
    }

    func test_defaults_andTitle() {
        let plain = PlannedBreak(title: "  ", hour: 9)
        XCTAssertEqual(plain.duration, 15 * 60)
        XCTAssertEqual(plain.weekdays, [2, 3, 4, 5, 6])
        XCTAssertEqual(plain.displayTitle, "Planned break")
        XCTAssertEqual(lunch.displayTitle, "Lunch")
    }

    // MARK: - Recurrence

    func test_nextOccurrence_repeatsOnItsWeekdays() {
        XCTAssertEqual(scheduler.nextOccurrence(after: march(2, 11, 59, 59))?.date, march(2, 12))
        XCTAssertEqual(scheduler.nextOccurrence(after: march(2, 12))?.date, march(3, 12), "Strictly after")
        XCTAssertEqual(scheduler.nextOccurrence(after: march(6, 13))?.date, march(9, 12), "Friday to Monday, across a clock change")
        breaks = [PlannedBreak(hour: 12, weekdays: [2])]
        XCTAssertEqual(scheduler.nextOccurrence(after: march(2, 12))?.date, march(9, 12))
    }

    func test_nextOccurrence_ignoresDisabledAndPicksTheEarliestThenLongest() {
        var early = PlannedBreak(title: "Early", hour: 11, minute: 55)
        let short = PlannedBreak(title: "Short", hour: 12, duration: 60)
        breaks = [short, lunch, early]
        XCTAssertEqual(scheduler.nextOccurrence(after: clock)?.plannedBreak, early)
        early.isEnabled = false
        breaks = [short, lunch, early]
        XCTAssertEqual(scheduler.nextOccurrence(after: clock)?.plannedBreak, lunch)
        breaks = [PlannedBreak(hour: 12, weekdays: []), early]
        XCTAssertNil(scheduler.nextOccurrence(after: clock))
    }

    func test_timeSkippedByDaylightSaving_movesForward() {
        breaks = [PlannedBreak(hour: 2, minute: 30, weekdays: [1])]
        XCTAssertEqual(scheduler.nextOccurrence(after: march(7, 12))?.date, march(8, 3))
    }

    // MARK: - Absorbing regular breaks

    func test_absorbWindow_isHalfTheWorkDurationUpToTenMinutes() {
        func absorbs(_ minute: Int, work: TimeInterval) -> Bool {
            scheduler.upcomingBreakAbsorbingDynamicBreak(at: march(2, 11, minute), workDuration: work * 60) != nil
        }
        XCTAssertTrue(absorbs(50, work: 20))
        XCTAssertFalse(absorbs(49, work: 20))
        XCTAssertFalse(absorbs(49, work: 60), "Never more than 10 minutes")
        XCTAssertTrue(absorbs(55, work: 10))
        XCTAssertFalse(absorbs(54, work: 10))
        breaks = []
        XCTAssertFalse(absorbs(59, work: 20))
    }

    func test_regularBreak_waitsForThePlannedOne() {
        workUntilFiveToTwelve()
        advance(19 * 60) // the reminder would appear now
        XCTAssertTrue(timerService.isAwaitingPlannedBreak)
        XCTAssertEqual(appState.timerState, .working(remaining: 6 * 60))
        XCTAssertFalse(timerService.isInPreBreakPhase)

        advance(6 * 60)
        XCTAssertFalse(appState.isOnBreak, "No regular break just before the planned one")
        scheduler.onDue?(lunch)
        XCTAssertEqual(appState.timerState, .onBreak(remaining: 30 * 60))
    }

    func test_regularBreak_startsIfThePlannedOneNeverComes() {
        workUntilFiveToTwelve()
        advance(19 * 60)
        breaks = [] // deleted meanwhile
        advance(6 * 60 + 5)
        XCTAssertEqual(appState.timerState, .onBreak(remaining: 20))
        XCTAssertNil(appState.activeBreakTitle)
    }

    func test_regularBreak_startsWhenNothingIsPlannedSoon() {
        clock = march(2, 9)
        timerService.start()
        advance(20 * 60)
        XCTAssertTrue(appState.isOnBreak)
    }

    func test_snoozingAndSkipping_applyToTheAwaitedBreak() {
        workUntilFiveToTwelve()
        advance(19 * 60)
        coordinator.snoozeAwaitedBreak(by: 300)
        timerService.postpone(by: 300)
        XCTAssertEqual(scheduler.upcomingBreakAbsorbingDynamicBreak(at: march(2, 12), workDuration: 1200)?.date, march(2, 12, 5))
        XCTAssertEqual(appState.timerState, .working(remaining: 11 * 60))
        XCTAssertTrue(timerService.isAwaitingPlannedBreak)

        coordinator.skipAwaitedBreak()
        timerService.skipPreBreak()
        XCTAssertNil(scheduler.upcomingBreakAbsorbingDynamicBreak(at: march(2, 11, 59), workDuration: 1200))
        XCTAssertFalse(timerService.isAwaitingPlannedBreak)
    }

    func test_startingEarly_startsTheAwaitedBreakAndTakesItOffTheSchedule() {
        workUntilFiveToTwelve()
        advance(19 * 60)
        coordinator.startNextBreak()
        XCTAssertEqual(appState.activeBreakTitle, "Lunch")
        XCTAssertNil(scheduler.upcomingBreakAbsorbingDynamicBreak(at: march(2, 11, 59), workDuration: 1200))
    }

    // MARK: - Planned before the regular break

    /// Start a 20 minute work cycle at 11:50, so lunch comes 10 minutes before the regular break.
    private func workUntilTenPastTwelve() {
        timerService.start()
    }

    func test_earlierPlannedBreak_getsTheReminder() {
        workUntilTenPastTwelve()
        advance(9 * 60 - 1)
        XCTAssertEqual(appState.timerState, .working(remaining: 11 * 60 + 1), "Too early to remind")
        XCTAssertFalse(timerService.isAwaitingPlannedBreak)
        advance(1)
        XCTAssertEqual(appState.timerState, .working(remaining: 60))
        XCTAssertTrue(timerService.isInPreBreakPhase)
        XCTAssertTrue(timerService.isAwaitingPlannedBreak)

        advance(60)
        XCTAssertFalse(appState.isOnBreak, "Left to the scheduler")
        scheduler.onDue?(lunch)
        XCTAssertEqual(appState.timerState, .onBreak(remaining: 30 * 60))
        XCTAssertEqual(appState.activeBreakTitle, "Lunch")
    }

    func test_earlierPlannedBreak_canBeSnoozedSkippedAndStartedEarly() {
        workUntilTenPastTwelve()
        advance(9 * 60)
        coordinator.snoozeAwaitedBreak(by: 300)
        timerService.postpone(by: 300)
        advance(1)
        XCTAssertEqual(appState.timerState, .working(remaining: 6 * 60 - 1))
        XCTAssertEqual(scheduler.upcoming(after: clock)?.date, march(2, 12, 5))

        advance(5 * 60)
        coordinator.skipAwaitedBreak()
        timerService.skipPreBreak()
        XCTAssertEqual(appState.timerState, .working(remaining: 20 * 60))
        XCTAssertEqual(scheduler.upcoming(after: clock)?.date, march(3, 12))

        clock = march(3, 11, 50)
        timerService.start()
        advance(9 * 60)
        coordinator.startNextBreak()
        XCTAssertEqual(appState.activeBreakTitle, "Lunch")
        XCTAssertEqual(scheduler.upcoming(after: clock)?.date, march(4, 12))
    }

    func test_earlierPlannedBreak_deletedDuringTheReminder_givesTheRegularOneBack() {
        workUntilTenPastTwelve()
        advance(9 * 60)
        breaks = []
        advance(1)
        XCTAssertEqual(appState.timerState, .working(remaining: 11 * 60 - 1))
        XCTAssertFalse(timerService.isAwaitingPlannedBreak)
    }

    func test_plannedBreak_deletedWhileSnoozed_postponesTheRegularOneToo() {
        // The regular break was due at 11:55, before lunch: it takes over the snoozed time.
        workUntilFiveToTwelve()
        advance(19 * 60)
        coordinator.snoozeAwaitedBreak(by: 300)
        timerService.postpone(by: 300)
        advance(7 * 60) // 12:01
        breaks = []
        advance(1)
        XCTAssertEqual(appState.timerState, .working(remaining: 4 * 60 - 1), "Not started without a reminder")
        advance(4 * 60 - 1)
        XCTAssertEqual(appState.timerState, .onBreak(remaining: 20))
        timerService.stop()

        // The regular break was due at 12:10, after lunch: it moves by as much.
        breaks = [lunch]
        clock = march(3, 11, 50)
        workUntilTenPastTwelve()
        advance(9 * 60)
        coordinator.snoozeAwaitedBreak(by: 300)
        timerService.postpone(by: 300)
        breaks = []
        advance(1)
        XCTAssertEqual(appState.timerState, .working(remaining: 16 * 60 - 1))
    }

    func test_plannedBreak_staysOnTheClockWhenTheScreenSleepsBriefly() {
        workUntilTenPastTwelve()
        advance(9 * 60)
        timerService.enterOffline(.displaySleep)
        clock.addTimeInterval(10)
        timerService.exitOffline(.displaySleep)
        timerService.tick()
        XCTAssertEqual(appState.timerState, .working(remaining: 50))
        breaks = []
        timerService.tick()
        XCTAssertEqual(appState.timerState, .working(remaining: 11 * 60), "Only work time was frozen")
    }

    func test_pausingBeforeAPlannedBreak_leavesTimeForTheNextReminder() {
        workUntilFiveToTwelve()
        advance(19 * 60)
        advance(3 * 60) // the regular break would have been at 11:55
        timerService.pause(reason: .smartPause(detector: "Video"))
        clock = march(2, 13)
        timerService.resume()
        timerService.tick()
        XCTAssertEqual(appState.timerState, .working(remaining: 60))
    }

    // MARK: - Delay while typing

    func test_due_whileTyping_waitsForAPause() {
        workUntilTenPastTwelve()
        advance(9 * 60)
        isTyping = true
        advance(60)
        coordinator.breakDue(lunch)
        XCTAssertFalse(appState.isOnBreak)
        advance(20)
        XCTAssertEqual(appState.timerState, .working(remaining: 0), "No regular break instead")
        isTyping = false
        advance(1)
        XCTAssertEqual(appState.activeBreakTitle, "Lunch")
    }

    func test_due_whileTyping_startsAfterAMinuteAtTheLatest() {
        workUntilTenPastTwelve()
        isTyping = true
        advance(10 * 60)
        coordinator.breakDue(lunch)
        advance(59)
        XCTAssertFalse(appState.isOnBreak)
        advance(1)
        XCTAssertEqual(appState.activeBreakTitle, "Lunch")
    }

    func test_due_whileTyping_canStillBeSnoozedOrSkipped() {
        workUntilTenPastTwelve()
        isTyping = true
        advance(9 * 60)
        advance(60)
        scheduler.fire(.init(plannedBreak: lunch, date: march(2, 12)))
        advance(20)
        coordinator.snoozeAwaitedBreak(by: 300)
        timerService.postpone(by: 300)
        XCTAssertNil(coordinator.pendingPlannedBreak)
        XCTAssertEqual(scheduler.upcoming(after: clock)?.date, march(2, 12, 5, 20))
        advance(1)
        XCTAssertEqual(appState.timerState, .working(remaining: 299))

        clock = march(2, 12, 5, 20)
        scheduler.fire(.init(plannedBreak: lunch, date: clock))
        coordinator.skipAwaitedBreak()
        XCTAssertNil(coordinator.pendingPlannedBreak)
        XCTAssertEqual(scheduler.upcoming(after: clock)?.date, march(3, 12), "Tomorrow's is left alone")
    }

    // MARK: - Firing

    func test_snoozedBreak_firesOnlyOnce_evenIfTheClockIsSetBack() throws {
        clock = march(2, 11, 59)
        scheduler.snoozeNext(by: 300)
        let snoozed = try XCTUnwrap(scheduler.upcoming(after: clock))
        XCTAssertEqual(snoozed.date, march(2, 12, 5))

        // Another break in between must not cancel it.
        scheduler.fire(.init(plannedBreak: PlannedBreak(hour: 12, minute: 2), date: march(2, 12, 2)))
        XCTAssertEqual(scheduler.upcoming(after: clock), snoozed)

        clock = snoozed.date
        scheduler.fire(snoozed)
        clock = march(2, 12, 1)
        XCTAssertEqual(scheduler.upcoming(after: clock)?.date, march(3, 12))
    }

    // MARK: - Due

    func test_due_whileWorking_usesOwnDurationAndTitle_untilItEnds() {
        timerService.start()
        coordinator.breakDue(lunch)
        XCTAssertEqual(appState.timerState, .onBreak(remaining: 30 * 60))
        XCTAssertEqual(appState.activeBreakTitle, "Lunch")
        advance(30 * 60)
        XCTAssertTrue(appState.isWorking)
        XCTAssertNil(appState.activeBreakTitle)

        timerService.startBreakNow()
        XCTAssertEqual(appState.timerState, .onBreak(remaining: 20), "Regular breaks keep their length")
    }

    func test_due_duringSmartPause_startsOnResumeWithinGracePeriod() {
        for (minutes, starts) in [(15.0, true), (15.1, false)] {
            timerService.start()
            timerService.pause(reason: .smartPause(detector: "Video"))
            coordinator.breakDue(lunch)
            XCTAssertEqual(coordinator.pendingPlannedBreak?.plannedBreak, lunch)
            XCTAssertFalse(appState.isOnBreak)
            coordinator.workResumed()
            XCTAssertNotNil(coordinator.pendingPlannedBreak, "Still paused")

            clock.addTimeInterval(minutes * 60)
            timerService.resume()
            coordinator.workResumed()
            XCTAssertEqual(appState.isOnBreak, starts, "\(minutes) min")
            XCTAssertNil(coordinator.pendingPlannedBreak)
            timerService.stop()
        }
    }

    func test_due_whileAway_waitsForTheUser() {
        let leave: [() -> Void] = [
            { self.timerService.enterOffline(.screenLock) },
            { self.timerService.beginIdle(since: self.clock) },
            { self.appState.currentActivity = DetectedActivity(type: .idle, appName: nil, startedAt: self.clock) },
        ]
        for (index, leave) in leave.enumerated() {
            timerService.start()
            leave()
            coordinator.breakDue(lunch)
            timerService.tick()
            XCTAssertFalse(appState.isOnBreak, "\(index)")
            XCTAssertEqual(coordinator.pendingPlannedBreak?.plannedBreak, lunch, "\(index)")

            clock.addTimeInterval(10)
            timerService.exitOffline(.screenLock)
            timerService.endIdle()
            appState.currentActivity = nil
            timerService.tick()
            XCTAssertEqual(appState.activeBreakTitle, "Lunch", "\(index)")
            XCTAssertNil(coordinator.pendingPlannedBreak, "\(index)")
            timerService.stop()
        }
    }

    func test_due_whileAway_isDroppedOnceTheAbsenceCountsAsABreak() {
        let absences: [(leave: () -> Void, comeBack: () -> Void)] = [
            ({ self.timerService.enterOffline(.screenLock) }, { self.timerService.exitOffline(.screenLock) }),
            ({ self.timerService.beginIdle(since: self.clock) }, { self.timerService.endIdle() }),
        ]
        for (index, absence) in absences.enumerated() {
            timerService.start()
            absence.leave()
            coordinator.breakDue(lunch)
            clock.addTimeInterval(5 * 60)
            absence.comeBack()
            XCTAssertNil(coordinator.pendingPlannedBreak, "\(index)")
            timerService.tick()
            XCTAssertEqual(appState.timerState, .working(remaining: 20 * 60), "\(index)")
            timerService.stop()
        }
    }

    func test_regularBreak_isHeldWhileAPlannedOneWaitsForTheUser() {
        workUntilFiveToTwelve()
        advance(19 * 60)
        timerService.beginIdle(since: clock)
        advance(6 * 60)
        coordinator.breakDue(lunch)
        advance(60)
        XCTAssertFalse(appState.isOnBreak)
        XCTAssertNotNil(coordinator.pendingPlannedBreak)
    }

    // MARK: - Long breaks

    func test_onlyPlannedBreaksOverFiveMinutes_areLong() {
        let cases: [(duration: TimeInterval, title: String?, isLong: Bool)] = [
            (301, "Lunch", true), (300, "Tea", false), (3600, nil, false),
        ]
        for (duration, title, isLong) in cases {
            timerService.start()
            timerService.startBreakNow(customDuration: duration, title: title)
            XCTAssertEqual(appState.isOnLongPlannedBreak, isLong, "\(duration)")
            advance(10)
            XCTAssertEqual(appState.isOnLongPlannedBreak, isLong, "\(duration), later on")
            timerService.skipBreak()
            XCTAssertFalse(appState.isOnLongPlannedBreak)
        }
    }

    func test_due_whileStoppedOrOutsideOfficeHours_isDropped() {
        coordinator.breakDue(lunch)
        XCTAssertEqual(appState.timerState, .stopped)
        XCTAssertNil(coordinator.pendingPlannedBreak)
        timerService.start()
        timerService.pause(reason: .officeHours)
        coordinator.breakDue(lunch)
        XCTAssertNil(coordinator.pendingPlannedBreak)
    }

    func test_due_duringAnotherBreak_followsIt() {
        timerService.start()
        timerService.startBreakNow()
        coordinator.breakDue(lunch)
        XCTAssertNil(appState.activeBreakTitle)
        advance(20)
        coordinator.workResumed()
        XCTAssertEqual(appState.activeBreakTitle, "Lunch")
    }
}
