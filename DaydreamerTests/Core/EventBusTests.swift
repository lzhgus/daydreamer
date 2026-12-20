import XCTest
import Combine
@testable import Daydreamer

final class EventBusTests: XCTestCase {
    var eventBus: EventBus!
    var cancellables: Set<AnyCancellable>!

    override func setUp() {
        eventBus = EventBus()
        cancellables = []
    }

    func test_publishAndReceive_breakStarted() {
        let expectation = expectation(description: "Received breakStarted")
        eventBus.on(AppEvent.self)
            .sink { event in
                if case .breakStarted = event { expectation.fulfill() }
            }
            .store(in: &cancellables)
        eventBus.send(AppEvent.breakStarted)
        waitForExpectations(timeout: 1)
    }

    func test_publishAndReceive_breakEnded() {
        let expectation = expectation(description: "Received breakEnded")
        eventBus.on(AppEvent.self)
            .sink { event in
                if case .breakEnded = event { expectation.fulfill() }
            }
            .store(in: &cancellables)
        eventBus.send(AppEvent.breakEnded)
        waitForExpectations(timeout: 1)
    }

    func test_multipleSubscribers_allReceive() {
        var count = 0
        let expectation = expectation(description: "Both received")
        expectation.expectedFulfillmentCount = 2
        for _ in 0..<2 {
            eventBus.on(AppEvent.self)
                .sink { _ in
                    count += 1
                    expectation.fulfill()
                }
                .store(in: &cancellables)
        }
        eventBus.send(AppEvent.breakStarted)
        waitForExpectations(timeout: 1)
        XCTAssertEqual(count, 2)
    }
}
