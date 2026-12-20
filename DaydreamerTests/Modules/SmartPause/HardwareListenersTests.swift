import XCTest
@testable import Daydreamer

final class HardwareListenersTests: XCTestCase {
    private let device = HardwareProperty(object: 1, selector: 1)
    private let process = HardwareProperty(object: 2, selector: 1)

    func test_watch_registersEachPropertyOnce() {
        var registered: [HardwareProperty] = []
        let listeners = HardwareListeners(register: { property, _ in registered.append(property); return true }, onChange: {})
        listeners.watch([device])
        listeners.watch([device, process])
        listeners.watch([device, process])
        XCTAssertEqual(registered, [device, process])
    }

    func test_changes_areCoalesced_andMutedWhileDisabled() {
        var handler: (() -> Void)?
        var changes = 0
        let changed = expectation(description: "change delivered")
        let listeners = HardwareListeners(register: { handler = $1; return true }, onChange: { changes += 1; changed.fulfill() })
        listeners.watch([device])
        handler?() // still disabled
        listeners.isEnabled = true
        handler?()
        handler?()
        wait(for: [changed], timeout: 5)
        XCTAssertEqual(changes, 1)
    }
}
