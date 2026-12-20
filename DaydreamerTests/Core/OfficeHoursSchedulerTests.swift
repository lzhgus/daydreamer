import XCTest
@testable import Daydreamer

final class OfficeHoursSchedulerTests: XCTestCase {
    private var clock = Date()
    private var hours = OfficeHours(isEnabled: true)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()

    /// Day 2 of March 2026 is a Monday.
    private func march(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func makeScheduler() -> OfficeHoursScheduler {
        OfficeHoursScheduler(now: { [unowned self] in self.clock }, calendar: calendar, hours: { [unowned self] in self.hours })
    }

    private func status(_ day: Int, _ hour: Int, _ minute: Int = 0) -> OfficeHoursScheduler.Status {
        clock = march(day, hour, minute)
        return makeScheduler().status
    }

    func test_disabled() {
        hours.isEnabled = false
        XCTAssertEqual(status(2, 3), .disabled)
    }

    func test_workday_boundaries() {
        XCTAssertEqual(status(2, 8, 59), .closed)
        XCTAssertEqual(status(2, 9), .open)
        XCTAssertEqual(status(2, 17, 59), .open)
        XCTAssertEqual(status(2, 18), .closed)
    }

    func test_weekend_isClosed() {
        XCTAssertEqual(status(7, 12), .closed)
        XCTAssertEqual(status(8, 12), .closed)
    }

    func test_overnight_belongsToTheDayItStarts() {
        hours.startHour = 22
        hours.endHour = 6
        XCTAssertEqual(status(2, 3), .closed, "Monday morning belongs to Sunday's shift")
        XCTAssertEqual(status(2, 22), .open)
        XCTAssertEqual(status(3, 5, 59), .open)
        XCTAssertEqual(status(3, 6), .closed)
        XCTAssertEqual(status(7, 3), .open, "Friday's shift runs into Saturday")
        XCTAssertEqual(status(7, 23), .closed)
    }

    func test_nextTransition() {
        func next(_ date: Date) -> Date? { hours.nextTransition(after: date, calendar: calendar) }
        XCTAssertEqual(next(march(2, 8)), march(2, 9))
        XCTAssertEqual(next(march(2, 9)), march(2, 18))
        XCTAssertEqual(next(march(6, 18)), march(9, 9), "Over the weekend, and a daylight saving change")
        hours.weekdays = [2]
        XCTAssertEqual(next(march(2, 18)), march(9, 9), "A full week ahead")
        hours.weekdays = []
        XCTAssertNil(next(march(2, 8)))
    }

    func test_manualStop_lastsUntilTheNextPeriod() {
        let scheduler = makeScheduler()
        clock = march(2, 10)
        scheduler.userStoppedTimer()
        XCTAssertEqual(scheduler.status, .stoppedByUser)
        clock = march(2, 17)
        XCTAssertEqual(scheduler.status, .stoppedByUser)
        clock = march(2, 20)
        XCTAssertEqual(scheduler.status, .closed)
        clock = march(3, 9)
        XCTAssertEqual(scheduler.status, .open)
    }

    func test_manualStart_endsTheManualStop() {
        let scheduler = makeScheduler()
        clock = march(2, 10)
        scheduler.userStoppedTimer()
        scheduler.userStartedTimer()
        XCTAssertEqual(scheduler.status, .open)
    }
}
