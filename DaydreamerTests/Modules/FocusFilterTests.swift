import XCTest
@testable import Daydreamer

@MainActor
final class FocusFilterTests: XCTestCase {
    private let suiteName = "FocusFilterTests"
    private var suite: UserDefaults!
    private var appState: AppState!
    private var timerService: MainTimerService!

    override func setUp() async throws {
        suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        suite.removePersistentDomain(forName: suiteName)
        appState = AppState()
        timerService = MainTimerService(appState: appState, eventBus: EventBus(), config: BreakScheduleConfig())
    }

    override func tearDown() async throws {
        timerService.stop()
        suite.removePersistentDomain(forName: suiteName)
    }

    private func actions() -> [FocusFilterBehavior.Action] {
        [FocusFilterBehavior.pause, .run, .noChange].map { $0.action(for: appState) }
    }

    // MARK: - Coordinator

    func test_apply_notifiesAndPersists() {
        let coordinator = FocusFilterCoordinator(suite: suite)
        XCTAssertEqual(coordinator.currentBehavior, .noChange)
        var received: [FocusFilterBehavior] = []
        coordinator.onChange = { received.append($0) }
        coordinator.apply(.pause)
        coordinator.apply(.run)
        XCTAssertEqual(received, [.pause, .run])
        XCTAssertEqual(FocusFilterCoordinator(suite: suite).currentBehavior, .run, "Survives a relaunch")
    }

    func test_filter_changesNothingByDefault() {
        XCTAssertEqual(DaydreamerFocusFilter().behavior, .noChange)
        XCTAssertEqual(Set(FocusFilterBehavior.caseDisplayRepresentations.keys), Set(FocusFilterBehavior.allCases))
    }

    // MARK: - Actions, in the order pause, run, no change

    func test_stoppedByUser_isOnlyStartedByRun() {
        XCTAssertEqual(actions(), [.none, .start, .none])
    }

    func test_working_isOnlyAffectedByPause() {
        timerService.start()
        XCTAssertEqual(actions(), [.pause, .none, .none])
    }

    func test_smartPause_isTakenOverByPause() {
        timerService.start()
        timerService.pause(reason: .smartPause(detector: "Video"))
        XCTAssertEqual(actions(), [.pause, .none, .none])
    }

    func test_break_mayFinish() {
        timerService.start()
        timerService.startBreakNow()
        XCTAssertEqual(actions(), [.none, .none, .none])
        timerService.skipBreak()
        XCTAssertEqual(actions(), [.pause, .none, .none])
    }

    func test_officeHoursPause_isOnlyEndedByRun() {
        timerService.start()
        timerService.pause(reason: .officeHours)
        XCTAssertTrue(appState.isSuspended)
        XCTAssertEqual(actions(), [.none, .start, .none])
    }

    func test_focusPause_endsWithRunOrNoChange() {
        timerService.start()
        timerService.pause(reason: .focusFilter)
        XCTAssertTrue(appState.isPausedForFocusFilter)
        XCTAssertTrue(appState.isSuspended)
        XCTAssertEqual(actions(), [.none, .resume, .resume])
        timerService.resume()
        XCTAssertTrue(appState.isWorking)
    }

    func test_timeSinceLastBreak_standsStillWhileSuspended() {
        appState.countTimeSinceLastBreak()
        XCTAssertEqual(appState.timeSinceLastBreak, 0, "Not running")
        timerService.start()
        appState.countTimeSinceLastBreak()
        XCTAssertEqual(appState.timeSinceLastBreak, 1)
        for reason in [PauseReason.focusFilter, .officeHours] {
            timerService.pause(reason: reason)
            appState.countTimeSinceLastBreak()
            timerService.resume()
        }
        XCTAssertEqual(appState.timeSinceLastBreak, 1)
        timerService.pause(reason: .smartPause(detector: "Video"))
        appState.countTimeSinceLastBreak()
        XCTAssertEqual(appState.timeSinceLastBreak, 2, "Still at the screen")
    }
}
