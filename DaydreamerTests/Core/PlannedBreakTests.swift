import XCTest
@testable import Daydreamer

final class PlannedBreakTests: XCTestCase {
    private var clock = Date()
    private var breaks: [PlannedBreak] = []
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
        appState = AppState()
        timerService = MainTimerService(
            appState: appState, eventBus: EventBus(), config: BreakScheduleConfig(),
            now: { [unowned self] in self.clock }, isUserInputActive: { false }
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

    func test_due_whileAway_completesSilently() {
        let leave: [() -> Void] = [
            { self.timerService.enterOffline(.screenLock) },
            { self.timerService.beginIdle(since: self.clock) },
            { self.appState.currentActivity = DetectedActivity(type: .idle, appName: nil, startedAt: self.clock) },
        ]
        for (index, leave) in leave.enumerated() {
            timerService.start()
            leave()
            coordinator.breakDue(lunch)
            XCTAssertFalse(appState.isOnBreak, "\(index)")
            XCTAssertNil(coordinator.pendingPlannedBreak, "\(index)")
            timerService.exitOffline(.screenLock)
            timerService.stop()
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
