import Defaults
import XCTest
@testable import Daydreamer

@MainActor
final class CommandRouterTests: XCTestCase {
    private let suiteName = "CommandRouterTests"
    private var storage: UserDefaults!
    private var appState: AppState!
    private var limits = BreakBudgetLimits()
    private var budget: BreakBudgetManager!
    private var difficulty = SkipDifficulty.casual
    private var today = DailyStats(date: Date())
    private var workRemaining: TimeInterval = 0
    /// Actions that reached the backend, in order.
    private var calls: [String] = []
    private var router: AppCommandRouter!

    override func setUp() async throws {
        storage = UserDefaults(suiteName: suiteName)
        storage.removePersistentDomain(forName: suiteName)
        appState = AppState()
        budget = BreakBudgetManager(limits: { [unowned self] in limits }, storage: storage)
        router = AppCommandRouter()
        router.bind(makeBackend())
    }

    override func tearDown() async throws {
        storage.removePersistentDomain(forName: suiteName)
    }

    private func makeBackend() -> AppCommandRouter.Backend {
        func log(_ name: String) -> () -> Void { { [unowned self] in calls.append(name) } }
        return AppCommandRouter.Backend(
            appState: appState,
            budget: budget,
            skipController: { [unowned self] in BreakSkipController(difficulty: difficulty) },
            workRemaining: { [unowned self] in workRemaining },
            todayStats: { [unowned self] in today },
            toggleTimer: log("toggleTimer"),
            startBreak: log("startBreak"),
            postpone: { [unowned self] in calls.append("postpone \(Int($0))") },
            skipBreak: log("skipBreak"),
            togglePaper: log("togglePaper"),
            cyclePaper: log("cyclePaper"),
            toggleDeskLamp: log("toggleDeskLamp"),
            toggleFocus: log("toggleFocus")
        )
    }

    private func setState(_ state: TimerState, elapsedInBreak: TimeInterval = 0) {
        appState.timerState = state
        appState.isRunning = state != .stopped
        appState.elapsedInBreak = elapsedInBreak
    }

    /// The command must fail with `expected` and never reach the backend.
    private func assertRefused(_ expected: AppCommandError, line: UInt = #line, _ command: () throws -> Void) {
        XCTAssertThrowsError(try command(), line: line) { XCTAssertEqual($0 as? AppCommandError, expected, line: line) }
        XCTAssertEqual(calls, [], line: line)
    }

    // MARK: - Timer

    func test_unboundRouter_refusesCommands() {
        let unbound = AppCommandRouter()
        assertRefused(.notReady) { try unbound.startTimer() }
        assertRefused(.notReady) { try unbound.togglePaper() }
        assertRefused(.notReady) { _ = try unbound.statusSnapshot() }
    }

    func test_startTimer_onlyWhenStopped() throws {
        try router.startTimer()
        XCTAssertEqual(calls, ["toggleTimer"])
        setState(.working(remaining: 60))
        try router.startTimer()
        XCTAssertEqual(calls, ["toggleTimer"])
    }

    func test_stopTimer_onlyWhenRunning() throws {
        try router.stopTimer()
        XCTAssertEqual(calls, [])
        setState(.working(remaining: 60))
        try router.stopTimer()
        XCTAssertEqual(calls, ["toggleTimer"])
    }

    func test_toggleTimer_worksBothWays() throws {
        try router.toggleTimer()
        setState(.working(remaining: 60))
        try router.toggleTimer()
        XCTAssertEqual(calls, ["toggleTimer", "toggleTimer"])
    }

    func test_stoppingDuringBreak_obeysSkipPolicy() {
        setState(.onBreak(remaining: 10), elapsedInBreak: 10)
        difficulty = .hardcore
        assertRefused(.skippingDisabled) { try router.stopTimer() }
        assertRefused(.skippingDisabled) { try router.toggleTimer() }
    }

    // MARK: - Breaks

    func test_startBreak_onlyWhenNotOnBreak() throws {
        try router.startBreak()
        setState(.onBreak(remaining: 10))
        try router.startBreak()
        XCTAssertEqual(calls, ["startBreak"])
    }

    func test_postpone_convertsMinutes() throws {
        setState(.working(remaining: 60))
        try router.postponeBreak(minutes: 5)
        try router.postponeBreak(minutes: 120)
        XCTAssertEqual(calls, ["postpone 300", "postpone 7200"])
    }

    func test_postpone_refusedWithoutBudget() {
        setState(.working(remaining: 60))
        limits.dailySnoozes = 1
        XCTAssertTrue(budget.useSnooze())
        assertRefused(.snoozeLimitReached) { try router.postponeBreak(minutes: 5) }
    }

    func test_postpone_refusedUnlessWorking() {
        for state in [TimerState.stopped, .onBreak(remaining: 10), .paused(reason: .officeHours)] {
            setState(state)
            assertRefused(.nothingToPostpone) { try router.postponeBreak(minutes: 5) }
        }
    }

    func test_postpone_refusesInvalidMinutes() {
        setState(.working(remaining: 60))
        for minutes in [Int.min, -5, 0, 121, Int.max] {
            assertRefused(.invalidMinutes) { try router.postponeBreak(minutes: minutes) }
        }
    }

    func test_skip_allowedWhenCasual() throws {
        setState(.onBreak(remaining: 10))
        try router.skipBreak()
        XCTAssertEqual(calls, ["skipBreak"])
    }

    func test_skip_refusedWhenHardcore() {
        setState(.onBreak(remaining: 10), elapsedInBreak: 1000)
        difficulty = .hardcore
        assertRefused(.skippingDisabled) { try router.skipBreak() }
    }

    func test_skip_balancedUnlocksAfterDelay() throws {
        difficulty = .balanced
        setState(.onBreak(remaining: 10), elapsedInBreak: 1)
        assertRefused(.skipNotYetAvailable) { try router.skipBreak() }
        appState.elapsedInBreak = 3
        try router.skipBreak()
        XCTAssertEqual(calls, ["skipBreak"])
    }

    func test_skip_refusedWithoutBudget() {
        setState(.onBreak(remaining: 10))
        limits.dailySkips = 1
        XCTAssertTrue(budget.useSkip())
        assertRefused(.skipLimitReached) { try router.skipBreak() }
    }

    func test_skip_refusedWithoutBreak() {
        setState(.working(remaining: 60))
        assertRefused(.noBreakRunning) { try router.skipBreak() }
    }

    // MARK: - Screen

    func test_screenCommands_reachBackend() throws {
        try router.togglePaper()
        try router.cyclePaper()
        try router.toggleDeskLamp()
        try router.toggleFocus()
        XCTAssertEqual(calls, ["togglePaper", "cyclePaper", "toggleDeskLamp", "toggleFocus"])
    }

    // MARK: - Status

    func test_statusJSON_hasEveryField() throws {
        setState(.working(remaining: 90))
        appState.focusOnEnabled = true
        today.activeSeconds = 600
        today.breaksTaken = 2
        today.naturalBreaks = 1
        let json = try decodedStatus()
        XCTAssertEqual(Set(json.keys), [
            "timerState", "remainingSeconds", "isRunning", "paperEnabled", "paperPreset", "deskLampEnabled",
            "focusEnabled", "todayActiveSeconds", "todayBreaks", "todayScreenScore",
        ])
        XCTAssertEqual(json["timerState"] as? String, "working")
        XCTAssertEqual(json["remainingSeconds"] as? Int, 90)
        XCTAssertEqual(json["isRunning"] as? Bool, true)
        XCTAssertEqual(json["paperEnabled"] as? Bool, Defaults[.paperEnabled])
        XCTAssertEqual(json["deskLampEnabled"] as? Bool, Defaults[.deskLampEnabled])
        XCTAssertNotNil((json["paperPreset"] as? String).flatMap(PaperTexturePreset.init))
        XCTAssertEqual(json["focusEnabled"] as? Bool, true)
        XCTAssertEqual(json["todayActiveSeconds"] as? Int, 600)
        XCTAssertEqual(json["todayBreaks"] as? Int, 3)
        XCTAssertEqual(json["todayScreenScore"] as? Int, 100)
    }

    func test_statusJSON_missingScoreIsNull() throws {
        XCTAssertTrue(try decodedStatus()["todayScreenScore"] is NSNull)
    }

    func test_status_timerStates() throws {
        workRemaining = 42
        let cases: [(TimerState, String, Int)] = [
            (.stopped, "stopped", 0), (.onBreak(remaining: 7), "onBreak", 7), (.paused(reason: .officeHours), "paused", 42),
        ]
        for (state, name, remaining) in cases {
            setState(state)
            let status = try router.statusSnapshot()
            XCTAssertEqual(status.timerState, name)
            XCTAssertEqual(status.remainingSeconds, remaining)
        }
    }

    private func decodedStatus() throws -> [String: Any] {
        let json = try router.statusSnapshot().json()
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    func test_eyeHealthSummary() {
        XCTAssertEqual(GetEyeHealthStatsIntent.summary(of: today), "No screen time recorded today.")
        today.activeSeconds = 600
        today.breaksTaken = 1
        let summary = GetEyeHealthStatsIntent.summary(of: today)
        XCTAssertTrue(summary.contains("1 break,"), summary)
        XCTAssertTrue(summary.contains("Screen Score 100"), summary)
    }

    // MARK: - AppleScript

    private func sdefCommands() throws -> [XMLElement] {
        let name = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "OSAScriptingDefinition") as? String)
        let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: nil))
        return try XMLDocument(contentsOf: url).nodes(forXPath: "/dictionary/suite/command").compactMap { $0 as? XMLElement }
    }

    func test_sdef_declaresEveryCommand() throws {
        XCTAssertEqual(try sdefCommands().compactMap { $0.attribute(forName: "name")?.stringValue }, [
            "start timer", "stop timer", "start break", "postpone break", "skip break",
            "toggle paper", "cycle paper", "toggle desk lamp", "toggle focus", "get status",
        ])
    }

    /// Runs every command the way an Apple event would, from its code in the sdef to the router.
    func test_scriptCommands_reachRouter() throws {
        AppCommandRouter.shared.bind(makeBackend())
        defer { AppCommandRouter.shared.bind(nil) }
        setState(.working(remaining: 60))

        for command in try sdefCommands() {
            let name = try XCTUnwrap(command.attribute(forName: "name")?.stringValue)
            if name == "skip break" { setState(.onBreak(remaining: 10)) }
            if name == "start timer" { setState(.stopped) }
            let script = try makeScriptCommand(command)
            let result = script.execute()
            XCTAssertEqual(script.scriptErrorNumber, 0, "\(name): \(script.scriptErrorString ?? "")")
            if name == "get status" { XCTAssertTrue((result as? String)?.hasPrefix("{") ?? false) }
            setState(.working(remaining: 60))
        }
        XCTAssertEqual(calls, [
            "toggleTimer", "toggleTimer", "startBreak", "postpone 300", "skipBreak",
            "togglePaper", "cyclePaper", "toggleDeskLamp", "toggleFocus",
        ])
    }

    func test_scriptCommand_passesMinutes_andReportsRefusal() throws {
        AppCommandRouter.shared.bind(makeBackend())
        defer { AppCommandRouter.shared.bind(nil) }
        let postpone = try XCTUnwrap(sdefCommands().first { $0.attribute(forName: "name")?.stringValue == "postpone break" })

        setState(.working(remaining: 60))
        let accepted = try makeScriptCommand(postpone)
        accepted.arguments = ["minutes": 10]
        _ = accepted.execute()
        XCTAssertEqual(calls, ["postpone 600"])

        setState(.stopped)
        let refused = try makeScriptCommand(postpone)
        _ = refused.execute()
        XCTAssertNotEqual(refused.scriptErrorNumber, 0)
        XCTAssertEqual(refused.scriptErrorString, AppCommandError.nothingToPostpone.message)
    }

    private func makeScriptCommand(_ element: XMLElement) throws -> NSScriptCommand {
        let code = try XCTUnwrap(element.attribute(forName: "code")?.stringValue)
        func fourCC(_ text: Substring) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
        let description = try XCTUnwrap(NSScriptSuiteRegistry.shared().commandDescription(
            withAppleEventClass: fourCC(code.prefix(4)), andAppleEventCode: fourCC(code.suffix(4))
        ), code)
        return description.createCommandInstance()
    }
}
