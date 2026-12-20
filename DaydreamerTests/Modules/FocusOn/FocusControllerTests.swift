import XCTest
import Combine
@testable import Daydreamer

final class FocusControllerTests: XCTestCase {
    var controller: FocusController!
    var appState: AppState!

    override func setUp() {
        appState = AppState()
        controller = FocusController(appState: appState)
    }

    override func tearDown() {
        controller.disable()
    }

    func test_initialState_isDisabled() {
        XCTAssertFalse(controller.isEnabled)
    }

    func test_enable_setsIsEnabled() {
        controller.enable()
        XCTAssertTrue(controller.isEnabled)
    }

    func test_disable_clearsIsEnabled() {
        controller.enable()
        controller.disable()
        XCTAssertFalse(controller.isEnabled)
    }

    func test_toggle_flipsState() {
        XCTAssertFalse(controller.isEnabled)
        controller.toggle()
        XCTAssertTrue(controller.isEnabled)
        controller.toggle()
        XCTAssertFalse(controller.isEnabled)
    }

    func test_enable_updatesAppState() {
        controller.enable()
        XCTAssertTrue(appState.focusOnEnabled)
        controller.disable()
        XCTAssertFalse(appState.focusOnEnabled)
    }

    func test_colorFromHex_black() {
        XCTAssertNotNil(FocusController.colorFromHex("000000"))
    }

    func test_colorFromHex_white() {
        XCTAssertNotNil(FocusController.colorFromHex("FFFFFF"))
    }

    func test_colorFromHex_invalid() {
        XCTAssertNil(FocusController.colorFromHex("xyz"))
    }

    // MARK: - Highlight mode

    private func window(_ number: Int, pid: pid_t, layer: Int = 0, alpha: Double = 1) -> [String: Any] {
        [
            kCGWindowNumber as String: number,
            kCGWindowOwnerPID as String: pid,
            kCGWindowLayer as String: layer,
            kCGWindowAlpha as String: alpha,
        ]
    }

    func test_targetWindow_dependsOnHighlightMode() {
        // Front to back; pid 7 is the focused app.
        let windows = [
            window(1, pid: 7, layer: 25), // menu/panel, not a normal window
            window(2, pid: 7),
            window(3, pid: 8),
            window(4, pid: 7),
            window(5, pid: 7, alpha: 0), // invisible helper window
            window(6, pid: 8),
        ]
        XCTAssertEqual(FocusController.targetWindowNumber(in: windows, pid: 7, mode: .singleWindow), 2)
        XCTAssertEqual(FocusController.targetWindowNumber(in: windows, pid: 7, mode: .allAppWindows), 4)
        XCTAssertNil(FocusController.targetWindowNumber(in: windows, pid: 9, mode: .singleWindow))
    }
}
