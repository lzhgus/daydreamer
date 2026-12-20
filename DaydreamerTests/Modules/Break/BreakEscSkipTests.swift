import XCTest
@testable import Daydreamer

final class BreakEscSkipTests: XCTestCase {
    private var appState: AppState!
    private var manager: BreakWindowManager!
    private var skips = 0

    override func setUp() {
        appState = AppState()
        manager = BreakWindowManager(appState: appState, eventBus: EventBus())
        skips = 0
    }

    private func doublePressEsc(_ difficulty: SkipDifficulty, elapsed: TimeInterval) {
        appState.elapsedInBreak = elapsed
        for _ in 0..<2 {
            manager.handleEscPress(skipController: BreakSkipController(difficulty: difficulty)) { skips += 1 }
        }
    }

    func test_casual_skipsImmediately() {
        doublePressEsc(.casual, elapsed: 0)
        XCTAssertEqual(skips, 1)
    }

    func test_balanced_blockedUntilDelayPasses() {
        doublePressEsc(.balanced, elapsed: 2)
        XCTAssertEqual(skips, 0)
        doublePressEsc(.balanced, elapsed: 3)
        XCTAssertEqual(skips, 1)
    }

    func test_balanced_pressDuringDelayDoesNotCountTowardsDoublePress() {
        let controller = BreakSkipController(difficulty: .balanced)
        appState.elapsedInBreak = 2
        manager.handleEscPress(skipController: controller) { skips += 1 }
        appState.elapsedInBreak = 3
        manager.handleEscPress(skipController: controller) { skips += 1 }
        XCTAssertEqual(skips, 0)
    }

    func test_hardcore_neverSkips() {
        doublePressEsc(.hardcore, elapsed: 0)
        doublePressEsc(.hardcore, elapsed: 1000)
        XCTAssertEqual(skips, 0)
    }
}
