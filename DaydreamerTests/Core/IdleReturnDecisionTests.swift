import XCTest
import Combine
@testable import Daydreamer

final class IdleReturnDecisionTests: XCTestCase {
    private let fullCycle: TimeInterval = 20 * 60
    private var timerService: MainTimerService!
    private var appState: AppState!
    private var clock: Date!
    private var announced: [LastIdleDecision] = []
    private var cancellables = Set<AnyCancellable>()

    override func setUp() {
        appState = AppState()
        let eventBus = EventBus()
        clock = Date(timeIntervalSinceReferenceDate: 0)
        timerService = MainTimerService(
            appState: appState, eventBus: eventBus, config: BreakScheduleConfig(),
            now: { [unowned self] in self.clock }, isUserInputActive: { false }
        )
        announced = []
        eventBus.on(AppEvent.self)
            .sink { [unowned self] in if case .returnedFromIdle(let decision) = $0 { self.announced.append(decision) } }
            .store(in: &cancellables)
        timerService.start()
    }

    override func tearDown() {
        timerService.stop()
        cancellables.removeAll()
    }

    /// Advance the clock the way the app does: `timeSinceLastBreak` follows real time.
    private func pass(_ seconds: TimeInterval) {
        clock.addTimeInterval(seconds)
        appState.timeSinceLastBreak += seconds
        timerService.tick()
    }

    /// Work 10 minutes, then leave for `duration`. The timer pauses after the idle threshold.
    private func goIdle(for duration: TimeInterval) {
        pass(600)
        let lastInput = clock!
        pass(120)
        timerService.beginIdle(since: lastInput)
        timerService.pause(reason: .idle)
        pass(duration - 120)
    }

    private func comeBack() {
        timerService.endIdle()
        timerService.resume()
    }

    func test_shortIdle_resumesTimer() {
        goIdle(for: 299)
        comeBack()
        XCTAssertEqual(appState.timerState, .working(remaining: 480))
        XCTAssertEqual(appState.breakCount, 0)
        XCTAssertEqual(appState.timeSinceLastBreak, 899)
        let decision = appState.lastIdleDecision
        XCTAssertEqual(decision?.kind, .resumedTimer)
        XCTAssertEqual(decision?.awayDuration, 299)
        XCTAssertEqual(decision?.previousRemaining, 480)
        XCTAssertEqual(decision?.previousTimeSinceBreak, 899)
        XCTAssertEqual(announced, [decision])
    }

    func test_longIdle_countsAsNaturalBreak() {
        goIdle(for: 300)
        comeBack()
        XCTAssertEqual(appState.timerState, .working(remaining: fullCycle))
        XCTAssertEqual(appState.breakCount, 1)
        XCTAssertEqual(appState.timeSinceLastBreak, 0)
        XCTAssertEqual(appState.lastIdleDecision?.kind, .countedAsBreak)
        XCTAssertEqual(appState.lastIdleDecision?.previousRemaining, 480)
        XCTAssertEqual(appState.lastIdleDecision?.previousTimeSinceBreak, 900)
    }

    func test_thresholdIsNeverShorterThanTheBreak() {
        timerService.updateConfig(BreakScheduleConfig(breakDuration: 400, idleResetThreshold: 300))
        goIdle(for: 399)
        comeBack()
        XCTAssertEqual(appState.lastIdleDecision?.kind, .resumedTimer)
    }

    // MARK: - Flipping

    func test_flip_undoesCountedBreakAndBack() {
        goIdle(for: 600)
        comeBack()
        pass(60)
        XCTAssertTrue(timerService.flipLastIdleDecision())
        XCTAssertEqual(appState.timerState, .working(remaining: 480 - 60), "Work since returning still counts")
        XCTAssertEqual(appState.breakCount, 0)
        XCTAssertEqual(appState.timeSinceLastBreak, 600 + 600 + 60)
        XCTAssertEqual(appState.lastIdleDecision?.kind, .resumedTimer)

        XCTAssertTrue(timerService.flipLastIdleDecision())
        XCTAssertEqual(appState.timerState, .working(remaining: fullCycle - 60))
        XCTAssertEqual(appState.breakCount, 1)
        XCTAssertEqual(appState.timeSinceLastBreak, 60)
    }

    func test_flip_countsResumedTimerAsBreakAndBack() {
        goIdle(for: 200)
        comeBack()
        XCTAssertTrue(timerService.flipLastIdleDecision())
        XCTAssertEqual(appState.timerState, .working(remaining: fullCycle))
        XCTAssertEqual(appState.breakCount, 1)
        XCTAssertEqual(appState.timeSinceLastBreak, 0)

        XCTAssertTrue(timerService.flipLastIdleDecision())
        XCTAssertEqual(appState.timerState, .working(remaining: 480))
        XCTAssertEqual(appState.breakCount, 0)
        XCTAssertEqual(appState.timeSinceLastBreak, 800)
    }

    func test_flip_whilePaused_appliesOnResume() {
        goIdle(for: 600)
        comeBack()
        timerService.pause(reason: .smartPause(detector: "Video"))
        XCTAssertTrue(timerService.flipLastIdleDecision())
        timerService.resume()
        XCTAssertEqual(appState.timerState, .working(remaining: 480))
    }

    func test_flip_expiresAfterFiveMinutes() {
        goIdle(for: 600)
        comeBack()
        pass(300)
        XCTAssertTrue(timerService.flipLastIdleDecision())
        pass(1)
        XCTAssertFalse(timerService.flipLastIdleDecision())
        XCTAssertEqual(appState.breakCount, 0)
    }

    func test_flip_unavailableOnceABreakStarts() {
        goIdle(for: 600)
        comeBack()
        timerService.startBreakNow()
        XCTAssertNil(appState.lastIdleDecision)
        XCTAssertFalse(timerService.flipLastIdleDecision())
    }

    // MARK: - Sleep and lock during idle

    func test_lockDuringIdle_countsOnceAndCanBeUndone() {
        goIdle(for: 200)
        timerService.enterOffline(.screenLock)
        pass(600)
        timerService.endIdle() // typing the password
        XCTAssertNil(appState.lastIdleDecision, "Not back until unlocked")
        timerService.exitOffline(.screenLock)
        timerService.resume()
        XCTAssertEqual(appState.breakCount, 1)
        XCTAssertEqual(announced.map(\.kind), [.countedAsBreak])
        XCTAssertEqual(appState.lastIdleDecision?.awayDuration, 800)

        XCTAssertTrue(timerService.flipLastIdleDecision())
        XCTAssertEqual(appState.breakCount, 0)
        XCTAssertEqual(appState.timerState, .working(remaining: 480))
    }

    func test_displaySleepDuringIdle_countsOnce() {
        goIdle(for: 200)
        timerService.enterOffline(.displaySleep)
        pass(600)
        timerService.exitOffline(.displaySleep)
        comeBack() // the idle detector notices a moment later
        XCTAssertEqual(appState.breakCount, 1)
        XCTAssertEqual(appState.lastIdleDecision?.kind, .countedAsBreak)
        XCTAssertEqual(appState.lastIdleDecision?.previousRemaining, 480)
    }

    func test_stayingAwayAfterABreak_isNotCountedAgain() {
        pass(600)
        let lastInput = clock!
        timerService.startBreakNow()
        pass(20)
        timerService.beginIdle(since: lastInput)
        timerService.pause(reason: .idle)
        pass(3600)
        comeBack()
        XCTAssertEqual(appState.breakCount, 1)
        XCTAssertNil(appState.lastIdleDecision)
        XCTAssertEqual(appState.timerState, .working(remaining: fullCycle))
    }

    func test_sleepOutsideOfficeHours_isNotABreak() {
        timerService.pause(reason: .officeHours)
        timerService.enterOffline(.systemSleep)
        pass(3600)
        timerService.exitOffline(.systemSleep)
        XCTAssertEqual(appState.breakCount, 0)
    }

    // MARK: - Banner

    func test_bannerText() {
        goIdle(for: 380)
        comeBack()
        XCTAssertEqual(IdleReturnBanner.message(for: announced[0]), "Counted as a natural break (6m away)")
        XCTAssertEqual(IdleReturnBanner.flipTitle(for: announced[0]), "Undo")
        timerService.flipLastIdleDecision()
        XCTAssertEqual(IdleReturnBanner.message(for: appState.lastIdleDecision!), "Welcome back — timer resumed")
        XCTAssertEqual(IdleReturnBanner.flipTitle(for: appState.lastIdleDecision!), "Count as break")
        XCTAssertEqual(IdleReturnBanner.formatAway(3900), "1h 5m")
    }
}
