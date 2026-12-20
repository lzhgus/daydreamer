import Foundation
import IOKit
import Combine

final class IdleTimeDetector: ActivityDetector {
    @Published private(set) var isIdle = false
    @Published private(set) var idleSeconds: TimeInterval = 0
    let activityType: ActivityType = .idle
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> {
        $currentActivity.eraseToAnyPublisher()
    }
    @Published private var currentActivity: DetectedActivity?
    var threshold: TimeInterval = 120
    private var timer: Timer?

    func start() {
        checkNow()
        timer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.checkNow()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isIdle = false
        idleSeconds = 0
        currentActivity = nil
    }

    private func checkNow() {
        let idle = Self.systemIdleTime()
        idleSeconds = idle
        isIdle = idle >= threshold
        if isIdle && currentActivity == nil {
            currentActivity = DetectedActivity(type: .idle, appName: nil, startedAt: Date(timeIntervalSinceNow: -idle))
        } else if !isIdle && currentActivity != nil {
            currentActivity = nil
        }
    }

    static func systemIdleTime() -> TimeInterval {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"), &iterator) == KERN_SUCCESS else { return 0 }
        defer { IOObjectRelease(iterator) }
        let entry = IOIteratorNext(iterator)
        guard entry != 0 else { return 0 }
        defer { IOObjectRelease(entry) }
        var unmanagedDict: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(entry, &unmanagedDict, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = unmanagedDict?.takeRetainedValue() as? [String: Any],
              let idleNanos = dict["HIDIdleTime"] as? Int64
        else { return 0 }
        return TimeInterval(idleNanos) / 1_000_000_000
    }
}
