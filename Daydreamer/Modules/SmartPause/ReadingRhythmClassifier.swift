import CoreGraphics
import Foundation

/// How many input events of each kind there have been since login. Only differences mean anything.
struct InputEventCounts: Equatable {
    var scrollWheel: UInt32 = 0
    var keyDown: UInt32 = 0
    var mouseClick: UInt32 = 0
    var mouseMoved: UInt32 = 0

    /// Only reads event counters, so no Input Monitoring permission is needed.
    static func currentSystemCounts() -> InputEventCounts {
        func count(_ types: CGEventType...) -> UInt32 {
            types.reduce(0) { $0 &+ CGEventSource.counterForEventType(.combinedSessionState, eventType: $1) }
        }
        return InputEventCounts(
            scrollWheel: count(.scrollWheel),
            keyDown: count(.keyDown),
            mouseClick: count(.leftMouseDown, .rightMouseDown, .otherMouseDown),
            mouseMoved: count(.mouseMoved)
        )
    }
}

/// Tells someone reading, who only scrolls now and then, from someone who left.
struct ReadingRhythmClassifier {
    enum State: Equatable {
        case activeWork
        case calmReading
        case away
    }

    /// Scrolling this soon after typing or clicking is still part of working.
    static let activeWindow: TimeInterval = 30

    let idleThreshold: TimeInterval
    private let now: () -> Date
    private let counts: () -> InputEventCounts
    private var lastCounts: InputEventCounts
    private var lastActiveAt: Date
    private var lastReadingAt = Date.distantPast

    init(
        idleThreshold: TimeInterval,
        now: @escaping () -> Date = Date.init,
        counts: @escaping () -> InputEventCounts = InputEventCounts.currentSystemCounts
    ) {
        self.idleThreshold = idleThreshold
        self.now = now
        self.counts = counts
        lastCounts = counts()
        lastActiveAt = now()
    }

    /// Idle time allowed while reading: twice as long, up to 5 minutes, but never less than usual.
    /// Also how long a scroll counts as reading.
    static func readingThreshold(for idleThreshold: TimeInterval) -> TimeInterval {
        max(idleThreshold, min(idleThreshold * 2, 5 * 60))
    }

    /// Compares the counters with the previous call. Call every few seconds.
    mutating func update() -> State {
        let date = now()
        let current = counts()
        if current.keyDown != lastCounts.keyDown || current.mouseClick != lastCounts.mouseClick {
            lastActiveAt = date
        } else if current.scrollWheel != lastCounts.scrollWheel || current.mouseMoved != lastCounts.mouseMoved {
            lastReadingAt = date
        }
        lastCounts = current

        if date.timeIntervalSince(lastActiveAt) < Self.activeWindow { return .activeWork }
        if lastReadingAt > lastActiveAt {
            return date.timeIntervalSince(lastReadingAt) < Self.readingThreshold(for: idleThreshold) ? .calmReading : .away
        }
        return date.timeIntervalSince(lastActiveAt) < idleThreshold ? .activeWork : .away
    }
}
