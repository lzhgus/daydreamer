import XCTest
import Combine
@testable import Daydreamer

final class MainTimerServiceTests: XCTestCase {
    var timerService: MainTimerService!
    var appState: AppState!
    var eventBus: EventBus!
    var cancellables: Set<AnyCancellable>!
    var clock: Date!
    var inputActive: Bool!

    override func setUp() {
        appState = AppState()
        eventBus = EventBus()
        clock = Date(timeIntervalSinceReferenceDate: 0)
        inputActive = false
        timerService = MainTimerService(
            appState: appState, eventBus: eventBus, config: BreakScheduleConfig(),
            now: { [unowned self] in self.clock },
            isUserInputActive: { [unowned self] in self.inputActive }
        )
        cancellables = []
    }

    private func advance(_ seconds: TimeInterval) {
        clock.addTimeInterval(seconds)
        timerService.tick()
    }

    private func preBreakCountdowns() -> () -> [TimeInterval] {
        var countdowns: [TimeInterval] = []
        eventBus.on(AppEvent.self)
            .sink { if case .preBreakStarted(let countdown) = $0 { countdowns.append(countdown) } }
            .store(in: &cancellables)
        return { countdowns }
    }

    override func tearDown() {
        timerService.stop()
    }

    func test_initialState_isStopped() {
        XCTAssertEqual(appState.timerState, .stopped)
        XCTAssertFalse(appState.isRunning)
    }

    func test_start_transitionsToWorking() {
        timerService.start()
        XCTAssertTrue(appState.isRunning)
        if case .working(let remaining) = appState.timerState {
            XCTAssertEqual(remaining, 20 * 60, accuracy: 1)
        } else {
            XCTFail("Expected .working state, got \(appState.timerState)")
        }
    }

    func test_stop_transitionsToStopped() {
        timerService.start()
        timerService.stop()
        XCTAssertEqual(appState.timerState, .stopped)
        XCTAssertFalse(appState.isRunning)
    }

    func test_pause_transitionsToPaused() {
        timerService.start()
        timerService.pause(reason: .manual)
        if case .paused = appState.timerState { } else { XCTFail("Expected .paused state") }
    }

    func test_resume_transitionsBackToWorking() {
        timerService.start()
        timerService.pause(reason: .manual)
        timerService.resume()
        XCTAssertTrue(appState.isWorking)
    }

    func test_startBreakNow_transitionsToOnBreak() {
        timerService.start()
        timerService.startBreakNow()
        XCTAssertTrue(appState.isOnBreak)
    }

    func test_skipBreak_transitionsToWorking() {
        timerService.start()
        timerService.startBreakNow()
        timerService.skipBreak()
        XCTAssertTrue(appState.isWorking)
    }

    func test_breakStarted_emitsEvent() {
        let expectation = expectation(description: "breakStarted event")
        eventBus.on(AppEvent.self)
            .sink { event in
                if case .breakStarted = event { expectation.fulfill() }
            }
            .store(in: &cancellables)
        timerService.start()
        timerService.startBreakNow()
        waitForExpectations(timeout: 1)
    }

    func test_breakEnded_incrementsBreakCount() {
        timerService.start()
        XCTAssertEqual(appState.breakCount, 0)
        timerService.startBreakNow()
        timerService.skipBreak()
        XCTAssertEqual(appState.breakCount, 1)
    }

    func test_finishedAndSkippedBreaks_sendDifferentEvents() {
        var events: [String] = []
        eventBus.on(AppEvent.self)
            .sink {
                if case .breakEnded = $0 { events.append("ended") }
                if case .breakSkipped = $0 { events.append("skipped") }
            }
            .store(in: &cancellables)
        timerService.start()
        timerService.startBreakNow()
        timerService.skipBreak()
        XCTAssertEqual(events, ["skipped"])
        timerService.startBreakNow()
        advance(20)
        XCTAssertEqual(events, ["skipped", "ended"])
        XCTAssertEqual(appState.elapsedInBreak, 20)
    }

    func test_isUserAtScreen() {
        XCTAssertFalse(timerService.isUserAtScreen)
        timerService.start()
        XCTAssertTrue(timerService.isUserAtScreen)
        timerService.enterOffline(.displaySleep)
        XCTAssertFalse(timerService.isUserAtScreen)
        timerService.exitOffline(.displaySleep)

        timerService.pause(reason: .smartPause(detector: "Video"))
        appState.currentActivity = DetectedActivity(type: .videoPlayback, appName: nil, startedAt: clock)
        XCTAssertTrue(timerService.isUserAtScreen, "Watching a video is still screen use")
        appState.currentActivity = DetectedActivity(type: .idle, appName: nil, startedAt: clock)
        XCTAssertFalse(timerService.isUserAtScreen)
        appState.currentActivity = nil
        timerService.resume()

        timerService.startBreakNow()
        XCTAssertFalse(timerService.isUserAtScreen)
    }

    func test_postpone_extendsWorkTime() {
        timerService.start()
        let before: TimeInterval
        if case .working(let r) = appState.timerState { before = r } else { return XCTFail() }
        timerService.postpone(by: 60)
        if case .working(let after) = appState.timerState {
            XCTAssertEqual(after, before + 60, accuracy: 1)
        } else {
            XCTFail("Expected .working state")
        }
    }

    // MARK: - Wall clock

    func test_remainingFollowsWallClock_notTickCount() {
        timerService.start()
        advance(300)
        XCTAssertEqual(appState.timerState, .working(remaining: 900))
    }

    func test_breakStartsAndEndsOnWallClock() {
        timerService.start()
        advance(20 * 60)
        XCTAssertEqual(appState.timerState, .onBreak(remaining: 20))
        advance(5)
        XCTAssertEqual(appState.timerState, .onBreak(remaining: 15))
        XCTAssertEqual(appState.elapsedInBreak, 5)
        advance(15)
        XCTAssertEqual(appState.timerState, .working(remaining: 20 * 60))
        XCTAssertEqual(appState.breakCount, 1)
    }

    func test_pausedTimeDoesNotCountAsWork() {
        timerService.start()
        advance(100)
        timerService.pause(reason: .manual)
        advance(500)
        timerService.resume()
        XCTAssertEqual(appState.timerState, .working(remaining: 1100))
    }

    func test_startBreakNow_duringBreak_doesNotRestartIt() {
        timerService.start()
        timerService.startBreakNow()
        advance(5)
        timerService.startBreakNow()
        XCTAssertEqual(appState.timerState, .onBreak(remaining: 15))
    }

    // MARK: - Sleep / lock

    func test_longSleep_countsAsNaturalBreak() {
        var naturalBreaks = 0
        eventBus.on(AppEvent.self)
            .sink { if case .naturalBreakTaken = $0 { naturalBreaks += 1 } }
            .store(in: &cancellables)
        timerService.start()
        advance(600)
        appState.timeSinceLastBreak = 600
        timerService.enterOffline(.systemSleep)
        advance(3600) // a tick landing before didWake must not start a break
        XCTAssertFalse(appState.isOnBreak)
        timerService.exitOffline(.systemSleep)
        XCTAssertEqual(appState.breakCount, 1)
        XCTAssertEqual(appState.timeSinceLastBreak, 0)
        XCTAssertEqual(appState.timerState, .working(remaining: 20 * 60))
        XCTAssertEqual(naturalBreaks, 1)
    }

    func test_sleepOfExactlyBreakDuration_countsAsNaturalBreak() {
        timerService.start()
        timerService.enterOffline(.displaySleep)
        advance(20)
        timerService.exitOffline(.displaySleep)
        XCTAssertEqual(appState.breakCount, 1)
    }

    func test_shortSleep_resumesWhereItLeftOff() {
        timerService.start()
        advance(20 * 60 - 5)
        timerService.enterOffline(.systemSleep)
        advance(19)
        timerService.exitOffline(.systemSleep)
        timerService.tick()
        XCTAssertEqual(appState.timerState, .working(remaining: 5))
        XCTAssertEqual(appState.breakCount, 0)
    }

    func test_overlappingOfflineReasons_countOnceWhenAllClear() {
        timerService.start()
        timerService.enterOffline(.displaySleep)
        clock.addTimeInterval(5)
        timerService.enterOffline(.systemSleep)
        clock.addTimeInterval(100)
        timerService.exitOffline(.systemSleep)
        XCTAssertEqual(appState.breakCount, 0, "Display is still asleep")
        timerService.exitOffline(.displaySleep)
        XCTAssertEqual(appState.breakCount, 1)
    }

    func test_unlock_clearsAllOfflineReasons() {
        timerService.start()
        timerService.enterOffline(.displaySleep)
        timerService.enterOffline(.screenLock)
        clock.addTimeInterval(100)
        timerService.exitOffline(.screenLock)
        XCTAssertEqual(appState.breakCount, 1)
    }

    func test_longLockWhilePaused_resumesWithFullCycle() {
        timerService.start()
        advance(600)
        timerService.enterOffline(.screenLock)
        timerService.pause(reason: .smartPause(detector: "Screen Locked"))
        advance(300)
        timerService.exitOffline(.screenLock)
        XCTAssertEqual(appState.breakCount, 1)
        timerService.resume()
        XCTAssertEqual(appState.timerState, .working(remaining: 20 * 60))
    }

    func test_breakFinishingWhileLocked_isNotCountedTwice() {
        timerService.start()
        timerService.startBreakNow()
        timerService.enterOffline(.displaySleep)
        advance(20)
        XCTAssertEqual(appState.breakCount, 1)
        advance(600)
        timerService.exitOffline(.displaySleep)
        timerService.tick()
        XCTAssertEqual(appState.breakCount, 1)
        XCTAssertEqual(appState.timerState, .working(remaining: 20 * 60))
    }

    func test_breakSleptThrough_endsOnWakeAndCountsOnce() {
        timerService.start()
        timerService.startBreakNow()
        timerService.enterOffline(.systemSleep)
        clock.addTimeInterval(600)
        timerService.exitOffline(.systemSleep)
        XCTAssertEqual(appState.breakCount, 1)
        XCTAssertEqual(appState.timerState, .working(remaining: 20 * 60))
    }

    // MARK: - Pre-break reminder

    func test_preBreakAdvance_controlsWhenReminderFires() {
        let countdowns = preBreakCountdowns()
        timerService.preBreakAdvanceSeconds = 120
        timerService.start()
        advance(20 * 60 - 121)
        XCTAssertEqual(countdowns(), [])
        advance(1)
        XCTAssertEqual(countdowns(), [120])
        XCTAssertTrue(timerService.isInPreBreakPhase)
        timerService.preBreakAdvanceSeconds = 30
        advance(1)
        XCTAssertEqual(countdowns(), [120], "A changed setting applies to the running countdown")
    }

    func test_snooze_doesNotImmediatelyRemindAgain() {
        timerService.preBreakAdvanceSeconds = 120
        timerService.start()
        advance(20 * 60 - 30)
        let countdowns = preBreakCountdowns()
        timerService.postpone(by: 60)
        advance(1)
        XCTAssertEqual(countdowns(), [])
        advance(59)
        XCTAssertEqual(countdowns(), [30])
    }

    // MARK: - Delay while typing

    func test_typing_delaysBreakUntilInputStops() {
        inputActive = true
        timerService.start()
        advance(20 * 60)
        XCTAssertEqual(appState.timerState, .working(remaining: 0))
        advance(10)
        XCTAssertFalse(appState.isOnBreak)
        inputActive = false
        advance(1)
        XCTAssertTrue(appState.isOnBreak)
    }

    func test_typing_delayIsCapped() {
        inputActive = true
        timerService.start()
        advance(20 * 60)
        advance(59)
        XCTAssertFalse(appState.isOnBreak)
        advance(1)
        XCTAssertTrue(appState.isOnBreak)
    }

    func test_typing_ignoredWhenSettingIsOff() {
        inputActive = true
        timerService.updateConfig(BreakScheduleConfig(delayWhileTyping: false))
        timerService.start()
        advance(20 * 60)
        XCTAssertTrue(appState.isOnBreak)
    }

    func test_postponeDuringTypingDelay_addsFullDuration() {
        inputActive = true
        timerService.start()
        advance(20 * 60)
        advance(30)
        timerService.postpone(by: 60)
        XCTAssertEqual(appState.timerState, .working(remaining: 60))
    }
}
