import XCTest
@testable import Daydreamer

@MainActor
final class BreakOverlayPolicyTests: XCTestCase {
    private let skipHint = "Press Esc twice to skip the break"

    // MARK: - Hint

    func test_casual_offersSkippingRightAway() {
        XCTAssertEqual(BreakSkipController(difficulty: .casual).hint(elapsedInBreak: 0), skipHint)
    }

    func test_balanced_countsDownThenOffersSkipping() {
        let controller = BreakSkipController(difficulty: .balanced)
        XCTAssertEqual(
            [0, 1, 2, 2.5, 3].map { controller.hint(elapsedInBreak: $0) },
            ["Skip unlocks in 3s...", "Skip unlocks in 2s...", "Skip unlocks in 1s...", "Skip unlocks in 1s...", skipHint]
        )
    }

    func test_strict_neverMentionsSkipping() {
        let controller = BreakSkipController(difficulty: .hardcore)
        for elapsed in [0.0, 3, 1000] {
            XCTAssertEqual(controller.hint(elapsedInBreak: elapsed), "Strict mode — enjoy a full rest")
        }
    }

    func test_outOfSkips_blocksSkippingWithoutClaimingStrictMode() {
        for difficulty in SkipDifficulty.allCases {
            let controller = BreakSkipController(difficulty: difficulty, isOutOfSkips: true)
            XCTAssertFalse(controller.canSkip(elapsedInBreak: 1000))
            XCTAssertEqual(controller.hint(elapsedInBreak: 1000), "No skips left today — enjoy a full rest")
        }
    }

    func test_hint_offersSkippingExactlyWhenAllowed() {
        for difficulty in SkipDifficulty.allCases {
            let controller = BreakSkipController(difficulty: difficulty)
            for elapsed in stride(from: 0.0, through: 6, by: 0.5) {
                XCTAssertEqual(controller.hint(elapsedInBreak: elapsed) == skipHint, controller.canSkip(elapsedInBreak: elapsed))
            }
        }
    }

    // MARK: - Preview

    func test_preview_endsByItselfAfterFiveSeconds() {
        let preview = BreakPreviewController()
        var changes: [Bool] = []
        preview.onChange = { changes.append($0) }
        preview.begin()
        XCTAssertEqual(preview.appState.timerState, .onBreak(remaining: 5))
        for _ in 0..<4 { preview.tick() }
        XCTAssertTrue(preview.isActive)
        XCTAssertEqual(preview.appState.timerState, .onBreak(remaining: 1))
        preview.tick()
        XCTAssertFalse(preview.isActive)
        XCTAssertEqual(changes, [true, false])
    }

    func test_preview_canBeClosedEarlyAndRestarted() {
        let preview = BreakPreviewController()
        var changes: [Bool] = []
        preview.onChange = { changes.append($0) }
        preview.begin()
        preview.tick()
        preview.close()
        preview.close()
        XCTAssertEqual(changes, [true, false], "Closing twice reports once")
        preview.tick()
        XCTAssertFalse(preview.isActive)
        preview.begin()
        XCTAssertEqual(preview.appState.elapsedInBreak, 0)
        XCTAssertEqual(preview.appState.timerState, .onBreak(remaining: 5))
    }

    /// Runs a whole preview next to a live work timer wired to stats the way the app does it.
    func test_preview_leavesTimerBreakCountAndStatsAlone() {
        let appState = AppState()
        let eventBus = EventBus()
        let timer = MainTimerService(appState: appState, eventBus: eventBus, config: BreakScheduleConfig(
            workDuration: 1200, breakDuration: 20, longBreakEnabled: true, longBreakInterval: 4, longBreakDuration: 180
        ))
        let stats = StatsStore(path: ":memory:")
        var events = 0
        let subscription = eventBus.on(AppEvent.self).sink { event in
            events += 1
            if case .breakEnded = event { stats.record(.breakTaken) }
            if case .breakSkipped = event { stats.record(.breakSkipped) }
        }
        defer { subscription.cancel(); timer.stop() }
        timer.start()
        let stateBefore = appState.timerState
        let eventsBefore = events

        let preview = BreakPreviewController()
        preview.begin()
        for _ in 0..<5 { preview.tick() }

        XCTAssertFalse(preview.isActive)
        XCTAssertEqual(appState.timerState, stateBefore)
        XCTAssertEqual(appState.breakCount, 0)
        XCTAssertEqual(preview.appState.breakCount, 0)
        XCTAssertEqual(events, eventsBefore)
        let today = stats.dailyStats(for: Date())
        XCTAssertEqual(today.restCount, 0)
        XCTAssertEqual(today.breaksSkipped, 0)
    }
}
