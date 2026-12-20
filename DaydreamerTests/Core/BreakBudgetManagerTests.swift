import XCTest
@testable import Daydreamer

final class BreakBudgetManagerTests: XCTestCase {
    private let suiteName = "BreakBudgetManagerTests"
    private var storage: UserDefaults!
    private var clock: Date!
    private var limits = BreakBudgetLimits()
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()

    override func setUp() {
        storage = UserDefaults(suiteName: suiteName)
        storage.removePersistentDomain(forName: suiteName)
        clock = calendar.date(from: DateComponents(year: 2026, month: 3, day: 2, hour: 23, minute: 59))
    }

    override func tearDown() {
        storage.removePersistentDomain(forName: suiteName)
    }

    private func makeBudget() -> BreakBudgetManager {
        BreakBudgetManager(
            now: { [unowned self] in self.clock }, calendar: calendar,
            limits: { [unowned self] in self.limits }, storage: storage
        )
    }

    func test_noLimits_isUnlimited() {
        let budget = makeBudget()
        for _ in 0..<50 {
            XCTAssertTrue(budget.useSnooze())
            XCTAssertTrue(budget.useSkip())
        }
        XCTAssertNil(budget.snoozesLeft)
        XCTAssertNil(budget.summary)
    }

    func test_perBreakLimit_resetsWithTheNextCycle() {
        limits.snoozesPerBreak = 2
        let budget = makeBudget()
        XCTAssertTrue(budget.useSnooze())
        XCTAssertEqual(budget.snoozesLeft, 1)
        XCTAssertTrue(budget.useSnooze())
        XCTAssertFalse(budget.useSnooze())
        XCTAssertFalse(budget.canSnooze)
        budget.beginNewCycle()
        XCTAssertEqual(budget.snoozesLeft, 2)
    }

    func test_dailySnoozeLimit_outlastsCyclesAndRelaunch() {
        limits = BreakBudgetLimits(snoozesPerBreak: 2, dailySnoozes: 3)
        let budget = makeBudget()
        XCTAssertTrue(budget.useSnooze())
        XCTAssertTrue(budget.useSnooze())
        budget.beginNewCycle()
        XCTAssertEqual(budget.snoozesLeft, 1, "The tighter limit applies")
        XCTAssertTrue(budget.useSnooze())
        budget.beginNewCycle()
        XCTAssertFalse(budget.useSnooze())
        XCTAssertFalse(makeBudget().canSnooze)
    }

    func test_dailyLimits_resetOnTheNextDay() {
        limits = BreakBudgetLimits(dailySnoozes: 3, dailySkips: 1)
        let budget = makeBudget()
        XCTAssertTrue(budget.useSnooze())
        XCTAssertTrue(budget.useSkip())
        XCTAssertFalse(budget.useSkip())
        XCTAssertEqual(budget.summary, "2 snoozes left · Daily skip limit reached")
        clock.addTimeInterval(60) // midnight
        XCTAssertEqual(budget.snoozesLeft, 3)
        XCTAssertTrue(budget.useSkip())
    }
}
