import XCTest
@testable import Daydreamer

final class BreakScheduleConfigTests: XCTestCase {
    func test_defaultConfig() {
        let config = BreakScheduleConfig()
        XCTAssertEqual(config.workDuration, 20 * 60)
        XCTAssertEqual(config.breakDuration, 20)
        XCTAssertEqual(config.longBreakInterval, 4)
        XCTAssertEqual(config.longBreakDuration, 3 * 60)
        XCTAssertTrue(config.longBreakEnabled)
    }

    func test_isLongBreak_every4th() {
        let config = BreakScheduleConfig()
        XCTAssertFalse(config.isLongBreak(breakCount: 1))
        XCTAssertFalse(config.isLongBreak(breakCount: 2))
        XCTAssertFalse(config.isLongBreak(breakCount: 3))
        XCTAssertTrue(config.isLongBreak(breakCount: 4))
        XCTAssertFalse(config.isLongBreak(breakCount: 5))
        XCTAssertTrue(config.isLongBreak(breakCount: 8))
    }

    func test_isLongBreak_disabled() {
        var config = BreakScheduleConfig()
        config.longBreakEnabled = false
        XCTAssertFalse(config.isLongBreak(breakCount: 4))
    }

    func test_breakDurationForCount() {
        let config = BreakScheduleConfig()
        XCTAssertEqual(config.breakDuration(forCount: 1), 20)
        XCTAssertEqual(config.breakDuration(forCount: 4), 3 * 60)
    }
}
