import XCTest
@testable import Daydreamer

final class DeepFocusRuleTests: XCTestCase {
    private let app = "com.example.editor"

    private func matches(_ condition: DeepFocusCondition, running: Bool, frontmost: Bool, fullscreen: Bool) -> Bool {
        DeepFocusAppRule(bundleID: app, appName: "Editor", condition: condition).matches(
            runningBundleIDs: running ? [app, "com.example.other"] : ["com.example.other"],
            frontmostBundleID: frontmost ? app : "com.example.other",
            isFrontmostFullscreen: fullscreen
        )
    }

    func test_whenOpen() {
        XCTAssertTrue(matches(.whenOpen, running: true, frontmost: false, fullscreen: false))
        XCTAssertFalse(matches(.whenOpen, running: false, frontmost: false, fullscreen: true))
    }

    func test_whenFrontmost() {
        XCTAssertTrue(matches(.whenFrontmost, running: true, frontmost: true, fullscreen: false))
        XCTAssertFalse(matches(.whenFrontmost, running: true, frontmost: false, fullscreen: false))
    }

    func test_whenFrontmostFullscreen() {
        XCTAssertTrue(matches(.whenFrontmostFullscreen, running: true, frontmost: true, fullscreen: true))
        XCTAssertFalse(matches(.whenFrontmostFullscreen, running: true, frontmost: true, fullscreen: false))
        XCTAssertFalse(matches(.whenFrontmostFullscreen, running: true, frontmost: false, fullscreen: true), "Another app is fullscreen")
    }

    func test_rule_survivesEncoding() throws {
        let rule = DeepFocusAppRule(bundleID: app, appName: "Editor", condition: .whenOpen)
        XCTAssertEqual(try JSONDecoder().decode(DeepFocusAppRule.self, from: JSONEncoder().encode(rule)), rule)
    }
}
