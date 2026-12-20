import XCTest
@testable import Daydreamer

final class BreakAudioFadeTests: XCTestCase {
    private let fadeIn = (0...100).map { BreakAudioService.perceptualGain(progress: Double($0) / 100) }

    func test_endpoints() {
        XCTAssertEqual(BreakAudioService.perceptualGain(progress: 0), 0)
        XCTAssertEqual(BreakAudioService.perceptualGain(progress: 1), 1)
    }

    func test_outOfRange_isClamped() {
        XCTAssertEqual(BreakAudioService.perceptualGain(progress: -0.5), 0)
        XCTAssertEqual(BreakAudioService.perceptualGain(progress: 1.5), 1)
    }

    func test_fadeIn_onlyRises_andFadeOut_onlyFalls() {
        for (a, b) in zip(fadeIn, fadeIn.dropFirst()) { XCTAssertLessThan(a, b) }
        let fadeOut = (0...100).map { BreakAudioService.perceptualGain(progress: 1 - Double($0) / 100) }
        XCTAssertEqual(fadeOut.first, 1)
        XCTAssertEqual(fadeOut.last, 0)
        for (a, b) in zip(fadeOut, fadeOut.dropFirst()) { XCTAssertGreaterThan(a, b) }
    }

    func test_startsAndEndsGently() {
        XCTAssertLessThan(fadeIn[1], 0.001)
        XCTAssertGreaterThan(fadeIn[99], 0.999)
        XCTAssertLessThan(fadeIn[50], 0.5, "Quieter than a linear ramp halfway, as hearing isn't linear")
    }
}
