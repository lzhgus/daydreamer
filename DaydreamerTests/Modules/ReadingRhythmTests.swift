import XCTest
@testable import Daydreamer

final class ReadingRhythmTests: XCTestCase {
    private var clock = Date(timeIntervalSinceReferenceDate: 0)
    private var counts = InputEventCounts()
    private var lastInputAt = Date(timeIntervalSinceReferenceDate: 0)
    private let idleThreshold: TimeInterval = 120

    private func makeClassifier() -> ReadingRhythmClassifier {
        ReadingRhythmClassifier(idleThreshold: idleThreshold, now: { [unowned self] in self.clock }, counts: { [unowned self] in self.counts })
    }

    private func makeDetector(detectsReading: Bool) -> IdleTimeDetector {
        let detector = IdleTimeDetector(
            now: { [unowned self] in self.clock },
            idleTime: { [unowned self] in self.clock.timeIntervalSince(self.lastInputAt) },
            inputCounts: { [unowned self] in self.counts }
        )
        detector.threshold = idleThreshold
        detector.detectsReading = detectsReading
        detector.start()
        return detector
    }

    private func input(_ kind: WritableKeyPath<InputEventCounts, UInt32>) {
        counts[keyPath: kind] &+= 1
        lastInputAt = clock
    }

    // MARK: - Classifier

    func test_typingAndClicking_areActiveWork() {
        var classifier = makeClassifier()
        for kind in [\InputEventCounts.keyDown, \.mouseClick] {
            clock.addTimeInterval(60)
            input(kind)
            input(\.scrollWheel) // scrolling between keystrokes doesn't matter
            XCTAssertEqual(classifier.update(), .activeWork)
        }
        clock.addTimeInterval(10)
        input(\.scrollWheel)
        XCTAssertEqual(classifier.update(), .activeWork, "Scrolled right after typing")
    }

    func test_occasionalScrollingOrMoving_isReading() {
        var classifier = makeClassifier()
        for kind in [\InputEventCounts.scrollWheel, \.mouseMoved, \.scrollWheel] {
            clock.addTimeInterval(200)
            input(kind)
            XCTAssertEqual(classifier.update(), .calmReading)
        }
        clock.addTimeInterval(239)
        XCTAssertEqual(classifier.update(), .calmReading)
        clock.addTimeInterval(1)
        XCTAssertEqual(classifier.update(), .away)
    }

    func test_noInputAfterTyping_isAwayAtTheUsualThreshold() {
        var classifier = makeClassifier()
        clock.addTimeInterval(60)
        input(\.keyDown)
        XCTAssertEqual(classifier.update(), .activeWork)
        clock.addTimeInterval(119)
        XCTAssertEqual(classifier.update(), .activeWork)
        clock.addTimeInterval(1)
        XCTAssertEqual(classifier.update(), .away)
    }

    func test_readingThreshold_doublesUpToFiveMinutesAndNeverShrinks() {
        XCTAssertEqual([60, 120, 200, 300, 600].map(ReadingRhythmClassifier.readingThreshold), [120, 240, 300, 300, 600])
    }

    func test_systemCounts_needNoPermission() {
        _ = InputEventCounts.currentSystemCounts()
    }

    // MARK: - Idle detection

    private func scrollOnce(_ detector: IdleTimeDetector) {
        clock.addTimeInterval(60)
        input(\.scrollWheel)
        detector.checkNow()
    }

    func test_reading_isNotIdleUntilTheUserReallyLeft() {
        let detector = makeDetector(detectsReading: true)
        defer { detector.stop() }
        scrollOnce(detector)
        clock.addTimeInterval(200)
        detector.checkNow()
        XCTAssertFalse(detector.isIdle)
        clock.addTimeInterval(40)
        detector.checkNow()
        XCTAssertTrue(detector.isIdle)
        input(\.scrollWheel)
        detector.checkNow()
        XCTAssertFalse(detector.isIdle, "Back again")
    }

    func test_readingDetectionOff_usesTheUsualThreshold() {
        let detector = makeDetector(detectsReading: false)
        defer { detector.stop() }
        scrollOnce(detector)
        clock.addTimeInterval(119)
        detector.checkNow()
        XCTAssertFalse(detector.isIdle)
        clock.addTimeInterval(1)
        detector.checkNow()
        XCTAssertTrue(detector.isIdle)
    }
}
