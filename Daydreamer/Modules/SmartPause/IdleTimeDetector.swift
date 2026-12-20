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
    /// Allow more time while the user seems to be reading.
    var detectsReading = false
    private var timer: Timer?
    private var readingRhythm: ReadingRhythmClassifier?
    private let now: () -> Date
    private let idleTime: () -> TimeInterval
    private let inputCounts: () -> InputEventCounts

    init(
        now: @escaping () -> Date = Date.init,
        idleTime: @escaping () -> TimeInterval = IdleTimeDetector.systemIdleTime,
        inputCounts: @escaping () -> InputEventCounts = InputEventCounts.currentSystemCounts
    ) {
        self.now = now
        self.idleTime = idleTime
        self.inputCounts = inputCounts
    }

    func start() {
        readingRhythm = detectsReading ? ReadingRhythmClassifier(idleThreshold: threshold, now: now, counts: inputCounts) : nil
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

    /// Called every few seconds by the timer, and directly by tests.
    func checkNow() {
        let idle = idleTime()
        idleSeconds = idle
        let isReading = readingRhythm?.update() == .calmReading
        isIdle = idle >= (isReading ? ReadingRhythmClassifier.readingThreshold(for: threshold) : threshold)
        if isIdle && currentActivity == nil {
            currentActivity = DetectedActivity(type: .idle, appName: nil, startedAt: now().addingTimeInterval(-idle))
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
