import Foundation
import Combine

enum AppEvent {
    case timerTick(remaining: TimeInterval)
    case breakStarted
    /// The break ran to its end.
    case breakEnded
    /// The user was away (sleep, lock or idle) long enough to count as a break.
    case naturalBreakTaken
    case returnedFromIdle(LastIdleDecision)
    case preBreakStarted(countdown: TimeInterval)
    case paused(reason: PauseReason)
    case resumed
    /// The break was cut short by the user.
    case breakSkipped
    case breakPostponed(by: TimeInterval)
    case appLaunched
    case appTerminating
    case activityDetected(DetectedActivity)
    case activityCleared(ActivityType)
}

enum PauseReason {
    case manual
    case smartPause(detector: String)
    case idle
    case officeHours
    /// A macOS Focus with a Daydreamer filter is on.
    case focusFilter
}

final class EventBus {
    private let subject = PassthroughSubject<Any, Never>()

    func send<E>(_ event: E) {
        subject.send(event)
    }

    func on<E>(_ eventType: E.Type) -> AnyPublisher<E, Never> {
        subject
            .compactMap { $0 as? E }
            .eraseToAnyPublisher()
    }
}
