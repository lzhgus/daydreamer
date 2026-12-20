import XCTest
@testable import Daydreamer

final class PreBreakNotifierTests: XCTestCase {
    /// The reminder sound plays whenever show() returns true.
    func test_show_reportsAppearingOnlyOnce() {
        let notifier = PreBreakNotifier()
        defer { notifier.dismiss() }
        XCTAssertTrue(notifier.show(countdown: 60))
        XCTAssertFalse(notifier.show(countdown: 59))

        notifier.dismissByUser()
        XCTAssertFalse(notifier.show(countdown: 58))

        notifier.resetDismissFlag()
        XCTAssertTrue(notifier.show(countdown: 60))
    }
}
