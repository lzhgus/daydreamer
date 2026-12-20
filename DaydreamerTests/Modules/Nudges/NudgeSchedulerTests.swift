import AppKit
import XCTest
@testable import Daydreamer

final class NudgeSchedulerTests: XCTestCase {
    private var clock = Date(timeIntervalSinceReferenceDate: 0)
    private var items: [NudgeItem] = []
    private var resets = true
    private var scheduler: NudgeScheduler!
    /// IDs shown, one entry per banner.
    private var shown: [[String]] = []

    override func setUp() {
        items = [.blink(every: 10 * 60), .posture(every: 20 * 60)]
        scheduler = NudgeScheduler(
            now: { [unowned self] in self.clock },
            items: { [unowned self] in self.items },
            resetsAfterBreak: { [unowned self] in self.resets }
        )
        scheduler.onDue = { [unowned self] in self.shown.append($0.map(\.id)) }
        scheduler.tick(canShow: true)
    }

    private func run(_ seconds: Int, canShow: Bool = true) {
        for _ in 0..<seconds {
            clock.addTimeInterval(1)
            scheduler.tick(canShow: canShow)
        }
    }

    private func custom(every interval: TimeInterval) -> NudgeItem {
        NudgeItem(id: "water", title: "Drink water", subtitle: "", symbol: "drop.fill", interval: interval)
    }

    func test_blinkAndPosture_followTheirIntervals() {
        run(10 * 60 - 1)
        XCTAssertEqual(shown, [])
        run(1)
        XCTAssertEqual(shown, [["blink"]])
        run(10 * 60)
        XCTAssertEqual(shown, [["blink"], ["blink", "posture"]], "Due together, shown together")
        run(10 * 60)
        XCTAssertEqual(shown.last, ["blink"])
    }

    func test_nudgesWithinTheMergeWindow_shareABanner() {
        items = [.blink(every: 600), custom(every: 615)]
        run(615)
        XCTAssertEqual(shown, [["blink", "water"]])
    }

    func test_nudgesFurtherApart_areShownSeparately() {
        items = [.blink(every: 600), custom(every: 620)]
        run(620)
        XCTAssertEqual(shown, [["blink"], ["water"]])
    }

    func test_scheduleStandsStillWhileSuspended() {
        run(9 * 60)
        run(3 * 60 * 60, canShow: false)
        XCTAssertEqual(shown, [])
        run(59)
        XCTAssertEqual(shown, [], "Nothing piled up while suspended")
        run(1)
        XCTAssertEqual(shown, [["blink"]])
    }

    func test_sleepDoesNotCountAsWork() {
        run(9 * 60)
        clock.addTimeInterval(8 * 60 * 60)
        scheduler.tick(canShow: true)
        XCTAssertEqual(shown, [])
    }

    func test_breakStartsIntervalsOver() {
        run(9 * 60)
        scheduler.breakFinished()
        run(9 * 60)
        XCTAssertEqual(shown, [])
        run(60)
        XCTAssertEqual(shown, [["blink"]])
    }

    func test_breakKeepsIntervals_whenResetIsOff() {
        resets = false
        run(9 * 60)
        scheduler.breakFinished()
        run(60)
        XCTAssertEqual(shown, [["blink"]])
    }

    func test_settingsChangesApplyRightAway() {
        run(5 * 60)
        items = [.blink(every: 2 * 60), custom(every: 3 * 60)]
        run(2 * 60)
        XCTAssertEqual(shown, [["blink"]])
        items = []
        run(60 * 60)
        XCTAssertEqual(shown, [["blink"]])
    }

    func test_allSymbolsExist() {
        let symbols = NudgeItem.symbolChoices.map(\.symbol) + NudgeItem.templates.map(\.symbol) + items.map(\.symbol)
        for symbol in symbols {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
        for template in NudgeItem.templates {
            XCTAssertTrue(NudgeItem.symbolChoices.contains { $0.symbol == template.symbol }, "The icon picker must list \(template.symbol)")
        }
    }

    @MainActor
    func test_banner_neverTakesFocusAndMergesWhileVisible() throws {
        let banner = NudgeBannerWindow()
        defer { banner.dismiss() }
        banner.show([.blink(every: 600)])
        let panel = try XCTUnwrap(banner.panel)
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.ignoresMouseEvents)
        XCTAssertEqual(panel.level, .floating)
        XCTAssertEqual(panel.sharingType, .none)
        XCTAssertEqual(panel.collectionBehavior, [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary])

        let singleHeight = panel.frame.height
        banner.show([.posture(every: 600)])
        XCTAssertFalse(panel.isVisible)
        XCTAssertGreaterThan(try XCTUnwrap(banner.panel).frame.height, singleHeight)
    }
}
