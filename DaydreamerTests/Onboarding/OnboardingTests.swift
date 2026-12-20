import Defaults
import XCTest
@testable import Daydreamer

final class OnboardingTests: XCTestCase {
    private let suiteName = "OnboardingTests"
    private var suite: UserDefaults!

    override func setUp() {
        suite = UserDefaults(suiteName: suiteName)
        suite.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() { suite.removePersistentDomain(forName: suiteName) }

    private func shouldShow(hasCompleted: Bool = false, isTesting: Bool = false) -> Bool {
        OnboardingPolicy.shouldShow(
            hasCompleted: hasCompleted,
            storedSettings: OnboardingPolicy.storedSettings(in: suite, domain: suiteName),
            isTesting: isTesting
        )
    }

    func test_newUser_seesIt() {
        XCTAssertTrue(shouldShow())
    }

    func test_registeredDefaultsAndSystemKeys_dontMakeAnExistingUser() {
        _ = Defaults.Key<TimeInterval>("workDuration", default: 20 * 60, suite: suite)
        XCTAssertNotNil(suite.object(forKey: "workDuration"), "Registered, though never saved")
        suite.set(true, forKey: "NSStatusItem Visible Item-0")
        XCTAssertTrue(shouldShow())
    }

    func test_existingUser_doesNot() {
        suite.set(20.0 * 60, forKey: "workDuration") // even when saved at its default value
        XCTAssertFalse(shouldShow())
    }

    func test_completed_isNotShownAgain() {
        XCTAssertFalse(shouldShow(hasCompleted: true))
    }

    func test_neverShownInTests() {
        XCTAssertFalse(shouldShow(isTesting: true))
        XCTAssertFalse(OnboardingPolicy.shouldShow(hasCompleted: false, storedSettings: [:]), "Detects XCTest by itself")
    }
}
