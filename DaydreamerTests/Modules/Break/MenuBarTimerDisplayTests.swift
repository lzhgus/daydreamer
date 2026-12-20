import XCTest
@testable import Daydreamer

final class MenuBarTimerDisplayTests: XCTestCase {
    func test_shortMinutes_roundsUp() {
        XCTAssertEqual(MenuBarTimerDisplay.format(remaining: 20 * 60, style: .shortMinutes), "20m")
        XCTAssertEqual(MenuBarTimerDisplay.format(remaining: 19 * 60 + 30, style: .shortMinutes), "20m")
        XCTAssertEqual(MenuBarTimerDisplay.format(remaining: 59, style: .shortMinutes), "1m")
        XCTAssertEqual(MenuBarTimerDisplay.format(remaining: 0, style: .shortMinutes), "0m")
    }

    func test_fullTime_format() {
        XCTAssertEqual(MenuBarTimerDisplay.format(remaining: 20 * 60, style: .fullTime), "20:00")
        XCTAssertEqual(MenuBarTimerDisplay.format(remaining: 90, style: .fullTime), "1:30")
        XCTAssertEqual(MenuBarTimerDisplay.format(remaining: 5, style: .fullTime), "0:05")
    }
}
