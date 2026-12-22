import XCTest
import Combine
@testable import Daydreamer

final class ActivityManagerTests: XCTestCase {
    private final class FakeDetector: ActivityDetector {
        let activityType: ActivityType
        let subject = CurrentValueSubject<DetectedActivity?, Never>(nil)
        var activityPublisher: AnyPublisher<DetectedActivity?, Never> { subject.eraseToAnyPublisher() }

        init(_ type: ActivityType) { activityType = type }
        private(set) var startCount = 0
        func start() { startCount += 1 }
        func stop() {}

        func set(active: Bool, since: Date = Date()) {
            subject.send(active ? DetectedActivity(type: activityType, appName: nil, startedAt: since) : nil)
        }
    }

    private var appState: AppState!
    private var timerService: MainTimerService!
    private var manager: ActivityManager!
    private var detectors: [FakeDetector] = []
    private var clock: Date!

    override func setUp() {
        appState = AppState()
        let eventBus = EventBus()
        clock = Date()
        timerService = MainTimerService(
            appState: appState, eventBus: eventBus, config: BreakScheduleConfig(),
            now: { [unowned self] in self.clock }, isUserInputActive: { false }
        )
        manager = ActivityManager(
            timerService: timerService, appState: appState, eventBus: eventBus,
            makeDetectors: { [unowned self] in self.detectors }
        )
        timerService.start()
    }

    override func tearDown() {
        manager.stop()
        timerService.stop()
    }

    /// Detector updates are delivered through the main queue.
    private func flushMainQueue() {
        let flushed = expectation(description: "main queue flushed")
        DispatchQueue.main.async { flushed.fulfill() }
        wait(for: [flushed], timeout: 5)
    }

    func test_start_whileRunning_doesNothing() {
        let video = FakeDetector(.videoPlayback)
        detectors = [video]
        manager.start()
        manager.start()
        XCTAssertEqual(video.startCount, 1)
        manager.stop()
        manager.start()
        XCTAssertEqual(video.startCount, 2)
    }

    func test_activity_pausesTimer() {
        let video = FakeDetector(.videoPlayback)
        detectors = [video]
        manager.start()
        video.set(active: true)
        flushMainQueue()
        XCTAssertTrue(manager.isPaused)
        XCTAssertFalse(appState.isWorking)
    }

    func test_restart_withDetectorDisabled_resumesTimer() {
        let video = FakeDetector(.videoPlayback)
        detectors = [video]
        manager.start()
        video.set(active: true)
        flushMainQueue()

        detectors = [] // user turned the detector off
        manager.restart()
        flushMainQueue()
        XCTAssertFalse(manager.isPaused)
        XCTAssertTrue(appState.isWorking)
    }

    func test_restart_withActivityOngoing_staysPaused() {
        let video = FakeDetector(.videoPlayback)
        detectors = [video]
        manager.start()
        video.set(active: true)
        flushMainQueue()

        manager.restart()
        flushMainQueue()
        XCTAssertTrue(manager.isPaused)
        XCTAssertFalse(appState.isWorking)
    }

    /// Set like a launch argument, which wins over the stored setting without overwriting it.
    private func withCooldown(_ seconds: TimeInterval, _ body: () -> Void) {
        let arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        UserDefaults.standard.setVolatileDomain(arguments.merging(["smartPauseCooldown": seconds]) { $1 }, forName: UserDefaults.argumentDomain)
        defer { UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain) }
        body()
    }

    func test_callEnding_resumesTimer_whileARealCallKeepsItPaused() {
        withCooldown(0) {
            let mic = FakeDetector(.meeting)
            detectors = [mic]
            manager.start()
            mic.subject.send(DetectedActivity(type: .meeting, appName: "Zoom", startedAt: clock))
            flushMainQueue()
            flushMainQueue()
            XCTAssertFalse(appState.isWorking, "Paused during the call")
            XCTAssertEqual(appState.currentActivity?.appName, "Zoom")

            mic.set(active: false) // e.g. only a system audio tap is left recording
            flushMainQueue()
            flushMainQueue() // the cooldown timer
            XCTAssertTrue(appState.isWorking)
            XCTAssertNil(appState.currentActivity)
        }
    }

    func test_callMovingToAnotherApp_updatesItsName() {
        let mic = FakeDetector(.meeting)
        detectors = [mic]
        manager.start()
        mic.subject.send(DetectedActivity(type: .meeting, appName: "Dia", startedAt: clock))
        mic.subject.send(DetectedActivity(type: .meeting, appName: "Zoom", startedAt: clock))
        flushMainQueue()
        XCTAssertEqual(appState.currentActivity?.appName, "Zoom")
        XCTAssertFalse(appState.isWorking)
    }

    func test_meeting_lastsUntilBothMicAndCameraAreInactive() {
        let mic = FakeDetector(.meeting)
        let camera = FakeDetector(.meeting)
        detectors = [mic, camera]
        mic.set(active: true)
        manager.start() // camera reports "inactive" right after mic reports "active"
        flushMainQueue()
        XCTAssertEqual(manager.activityStack.map(\.type), [.meeting])
        mic.set(active: false)
        flushMainQueue()
        XCTAssertTrue(manager.activityStack.isEmpty)
    }

    // MARK: - Idle

    func test_idle_pausesAndResumesWithoutCooldown() {
        let idle = FakeDetector(.idle)
        detectors = [idle]
        manager.start()
        let left = clock!
        clock.addTimeInterval(120)
        idle.set(active: true, since: left)
        flushMainQueue()
        XCTAssertFalse(appState.isWorking)

        clock.addTimeInterval(600)
        idle.set(active: false)
        flushMainQueue()
        XCTAssertTrue(appState.isWorking)
        XCTAssertFalse(manager.isPaused)
        XCTAssertEqual(appState.lastIdleDecision?.kind, .countedAsBreak)
        XCTAssertEqual(appState.breakCount, 1)
    }

    func test_idleWhileWatchingVideo_isNotABreak() {
        let idle = FakeDetector(.idle), video = FakeDetector(.videoPlayback)
        detectors = [video, idle]
        manager.start()
        video.set(active: true)
        idle.set(active: true, since: clock)
        flushMainQueue()
        clock.addTimeInterval(3600)
        idle.set(active: false)
        flushMainQueue()
        XCTAssertNil(appState.lastIdleDecision)
        XCTAssertEqual(appState.breakCount, 0)
        XCTAssertFalse(appState.isWorking, "The video is still playing")
    }

    func test_activityOngoingAfterABreak_pausesAgain() {
        let focus = FakeDetector(.deepFocusApp)
        detectors = [focus]
        manager.start()
        focus.set(active: true)
        flushMainQueue()
        timerService.startBreakNow()
        timerService.skipBreak()
        XCTAssertTrue(appState.isWorking)
        manager.resetIgnoredActivities() // what the app does when a break ends
        XCTAssertFalse(appState.isWorking)
    }

    func test_ignoredActivity_pausesAgainAfterTheNextBreak() {
        let focus = FakeDetector(.deepFocusApp)
        detectors = [focus]
        manager.start()
        focus.set(active: true)
        flushMainQueue()
        manager.ignoreActivityForSession(.deepFocusApp)
        XCTAssertTrue(manager.activityStack.isEmpty)
        manager.resetIgnoredActivities()
        XCTAssertEqual(manager.activityStack.map(\.type), [.deepFocusApp])
    }
}
