import XCTest
@testable import Daydreamer

final class BreakSkipControllerTests: XCTestCase {
    func test_casual_alwaysAllowsSkip() {
        let controller = BreakSkipController(difficulty: .casual)
        XCTAssertTrue(controller.canSkip(elapsedInBreak: 0))
        XCTAssertTrue(controller.canSkip(elapsedInBreak: 1))
    }

    func test_balanced_deniesInitially_allowsAfterDelay() {
        let controller = BreakSkipController(difficulty: .balanced)
        XCTAssertFalse(controller.canSkip(elapsedInBreak: 0))
        XCTAssertFalse(controller.canSkip(elapsedInBreak: 2))
        XCTAssertTrue(controller.canSkip(elapsedInBreak: 3))
        XCTAssertTrue(controller.canSkip(elapsedInBreak: 10))
    }

    func test_hardcore_neverAllowsSkip() {
        let controller = BreakSkipController(difficulty: .hardcore)
        XCTAssertFalse(controller.canSkip(elapsedInBreak: 0))
        XCTAssertFalse(controller.canSkip(elapsedInBreak: 100))
    }

    func test_balanced_customDelay() {
        let controller = BreakSkipController(difficulty: .balanced, skipDelay: 5)
        XCTAssertFalse(controller.canSkip(elapsedInBreak: 4))
        XCTAssertTrue(controller.canSkip(elapsedInBreak: 5))
    }
}
