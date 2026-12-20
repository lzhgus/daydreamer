import XCTest
@testable import Daydreamer

final class IdleTimeDetectorTests: XCTestCase {
    func test_systemIdleTime_returnsNonNegative() {
        let idleTime = IdleTimeDetector.systemIdleTime()
        XCTAssertGreaterThanOrEqual(idleTime, 0)
    }
}
