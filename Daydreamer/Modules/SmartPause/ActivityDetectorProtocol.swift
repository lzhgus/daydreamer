// Daydreamer/Modules/SmartPause/ActivityDetectorProtocol.swift
import Foundation
import Combine

/// The type of activity a detector monitors. Raw values are English, for logs; show `displayName`.
enum ActivityType: String, CaseIterable {
    case meeting = "On a Call"
    case videoPlayback = "Video"
    case calendarEvent = "In a Meeting"
    case gaming = "Gaming"
    case deepFocusApp = "Deep Focus"
    case fullscreen = "Fullscreen"
    case idle = "Idle"
    case screenLock = "Screen Locked"

    var displayName: String { L10n.string(rawValue) }

    /// Activities where the user looks at the screen without touching the keyboard or mouse,
    /// so being idle doesn't mean resting.
    var isWatchedWithoutInput: Bool {
        switch self {
        case .meeting, .videoPlayback, .gaming: return true
        case .calendarEvent, .deepFocusApp, .fullscreen, .idle, .screenLock: return false
        }
    }
}

/// Information about a currently detected activity.
struct DetectedActivity: Equatable {
    let type: ActivityType
    /// The app that triggered the detection (e.g., "Zoom", "Safari").
    let appName: String?
    /// When the activity was first detected.
    let startedAt: Date

    static func == (lhs: DetectedActivity, rhs: DetectedActivity) -> Bool {
        lhs.type == rhs.type && lhs.appName == rhs.appName
    }
}

/// Protocol all activity detectors conform to.
protocol ActivityDetector: AnyObject {
    var activityType: ActivityType { get }
    /// Publisher that emits the current detected activity, or nil when inactive.
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> { get }
    func start()
    func stop()
}
