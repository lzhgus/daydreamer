import Defaults
import XCTest
@testable import Daydreamer

final class PreBreakCueTests: XCTestCase {
    private var notifier: PreBreakNotifier!
    private var arguments: [String: Any] = [:]

    override func setUp() {
        arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        use(glow: true, hugger: true)
        notifier = PreBreakNotifier()
    }

    override func tearDown() {
        notifier.dismiss()
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    /// Set like launch arguments, which win over the stored settings without overwriting them.
    private func use(glow: Bool, hugger: Bool) {
        let cues = ["preBreakEdgeGlowEnabled": glow, "preBreakMouseHuggerEnabled": hugger]
        UserDefaults.standard.setVolatileDomain(arguments.merging(cues) { $1 }, forName: UserDefaults.argumentDomain)
    }

    /// Whether the glow and the pointer countdown are visible.
    private func cues(at countdown: Int) -> [Bool] {
        notifier.show(countdown: countdown)
        return [!notifier.edgeGlow.windows.isEmpty, notifier.mouseHugger.panel != nil]
    }

    // MARK: - Timing

    func test_cues_appearInTheLastSeconds() throws {
        try XCTSkipIf(NSScreen.screens.isEmpty, "The glow needs a screen")
        XCTAssertEqual(cues(at: 16), [false, false])
        XCTAssertEqual(cues(at: 15), [true, false])
        XCTAssertEqual(cues(at: 11), [true, false])
        XCTAssertEqual(cues(at: 10), [true, true])
        XCTAssertEqual(cues(at: 1), [true, true])
        XCTAssertEqual(cues(at: 0), [true, false], "Typing may hold the break back here")
        XCTAssertEqual(cues(at: 60), [false, false], "Snoozed")
    }

    func test_cues_followTheirSettings() {
        use(glow: false, hugger: false)
        XCTAssertEqual(cues(at: 5), [false, false])
        use(glow: false, hugger: true)
        XCTAssertEqual(cues(at: 4), [false, true])
    }

    func test_dismissing_cleansUp() {
        _ = cues(at: 5)
        XCTAssertNotNil(notifier.mouseHugger.followTimer)
        notifier.dismiss()
        XCTAssertTrue(notifier.edgeGlow.windows.isEmpty)
        XCTAssertNil(notifier.mouseHugger.panel)
        XCTAssertNil(notifier.mouseHugger.followTimer)

        notifier.dismissByUser()
        XCTAssertEqual(cues(at: 5), [false, false], "Closing the reminder also silences the cues")
    }

    // MARK: - Glow windows

    func test_glowWindow_coversAnyScreenAndStaysOutOfTheWay() throws {
        for frame in [NSRect(x: -1728, y: 0, width: 1728, height: 1117), NSRect(x: 1920, y: -37, width: 1280, height: 800)] {
            let window = ScreenEdgeGlowOverlay.makeWindow(screenFrame: frame, isBreathing: true)
            XCTAssertEqual(window.frame, frame)
            XCTAssertTrue(window.ignoresMouseEvents)
            XCTAssertEqual(window.sharingType, .none)
            XCTAssertTrue(window.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .stationary]))

            let bounds = NSRect(origin: .zero, size: frame.size)
            XCTAssertEqual(window.contentView?.frame, bounds)
            let edges = try XCTUnwrap(window.contentView?.layer?.sublayers?.first?.sublayers)
            XCTAssertEqual(edges.count, 4)
            for edge in edges {
                XCTAssertTrue(bounds.contains(edge.frame))
                XCTAssertFalse(edge.frame.contains(CGPoint(x: bounds.midX, y: bounds.midY)), "The center stays clear")
            }
        }
    }

    func test_glow_onlyBreathesWithoutReduceMotion() throws {
        for isBreathing in [true, false] {
            let window = ScreenEdgeGlowOverlay.makeWindow(screenFrame: NSRect(x: 0, y: 0, width: 800, height: 600), isBreathing: isBreathing)
            let glow = try XCTUnwrap(window.contentView?.layer?.sublayers?.first)
            XCTAssertEqual(glow.animationKeys()?.isEmpty ?? true, !isBreathing)
        }
    }

    // MARK: - Pointer countdown

    func test_huggerOrigin_isBelowRightOfThePointer() {
        let origin = MouseHuggerOverlay.targetOrigin(
            pointer: NSPoint(x: 400, y: 300), panelSize: NSSize(width: 40, height: 24), screenFrame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        XCTAssertEqual(origin, NSPoint(x: 416, y: 276))
    }

    func test_huggerOrigin_staysOnScreenInEveryCorner() {
        let size = NSSize(width: 60, height: 30)
        for screen in [NSRect(x: 0, y: 0, width: 800, height: 600), NSRect(x: -1000, y: -200, width: 1000, height: 700)] {
            for x in [screen.minX, screen.maxX] {
                for y in [screen.minY, screen.maxY] {
                    let pointer = NSPoint(x: x, y: y)
                    let panel = NSRect(origin: MouseHuggerOverlay.targetOrigin(pointer: pointer, panelSize: size, screenFrame: screen), size: size)
                    XCTAssertTrue(screen.contains(panel), "\(pointer): \(panel)")
                    XCTAssertFalse(panel.contains(pointer), "Must not cover what the user points at")
                }
            }
        }
    }
}
