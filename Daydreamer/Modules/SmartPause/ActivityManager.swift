// Daydreamer/Modules/SmartPause/ActivityManager.swift
import Foundation
import Combine
import Defaults
import os.log

final class ActivityManager {
    private(set) var isPaused = false
    private(set) var activityStack: [DetectedActivity] = []
    /// Activities the user chose to "Ignore till next break"
    private(set) var ignoredForSession: Set<ActivityType> = []

    private let timerService: MainTimerService
    private let appState: AppState
    private let eventBus: EventBus
    private let log = Logger(subsystem: "com.awesomemacapp.daydreamer", category: "ActivityManager")

    private var detectors: [ActivityDetector] = []
    /// Overrides the settings-based detector list in tests.
    private let makeDetectors: (() -> [ActivityDetector])?
    private var cancellables = Set<AnyCancellable>()
    private var cooldownTimer: Timer?
    /// Latest activity from each detector that currently sees one.
    private var detectedActivities: [ObjectIdentifier: DetectedActivity] = [:]
    /// When a call, video or game last ended. Being idle before that wasn't resting.
    private var watchingEndedAt: Date = .distantPast

    private let micDetector = MicrophoneDetector()
    private let cameraDetector = CameraDetector()
    private let videoDetector = VideoPlaybackDetector()
    private let fullscreenDetector = FullscreenDetector()
    private let gameDetector = GameDetector()
    private let calendarDetector = CalendarMeetingDetector()
    private let deepFocusDetector = DeepFocusAppDetector()
    private let idleDetector = IdleTimeDetector()
    private let screenLockDetector = ScreenLockDetector()

    var cooldownDuration: TimeInterval { Defaults[.smartPauseCooldown] }

    init(
        timerService: MainTimerService, appState: AppState, eventBus: EventBus,
        makeDetectors: (() -> [ActivityDetector])? = nil
    ) {
        self.makeDetectors = makeDetectors
        self.timerService = timerService
        self.appState = appState
        self.eventBus = eventBus
    }

    /// Does nothing while already running.
    func start() {
        guard detectors.isEmpty else { return }
        for detector in makeDetectors?() ?? enabledDetectors() {
            addDetector(detector)
        }
        log.info("ActivityManager started with \(self.detectors.count) detectors")
    }

    /// Apply changed settings: rebuild the detector list and re-evaluate from scratch.
    func restart() {
        let wasPaused = isPaused
        let ignored = ignoredForSession
        stop()
        ignoredForSession = ignored
        // Whatever paused the timer may no longer be monitored. Detectors that still see
        // activity report it on the next run loop pass and pause again.
        if wasPaused { timerService.resume() }
        start()
    }

    private func enabledDetectors() -> [ActivityDetector] {
        var enabled: [ActivityDetector] = []
        if Defaults[.smartPauseEnabled] {
            if Defaults[.smartPauseMeetings] { enabled += [micDetector, cameraDetector] }
            if Defaults[.smartPauseVideo] { enabled.append(videoDetector) }
            if Defaults[.smartPauseFullscreen] { enabled.append(fullscreenDetector) }
            if Defaults[.smartPauseGaming] { enabled.append(gameDetector) }
            if Defaults[.smartPauseCalendar] { enabled.append(calendarDetector) }
            if Defaults[.smartPauseDeepFocusApps] && !Defaults[.deepFocusAppRules].isEmpty {
                deepFocusDetector.rules = Defaults[.deepFocusAppRules]
                enabled.append(deepFocusDetector)
            }
        }
        if Defaults[.idlePauseEnabled] {
            idleDetector.threshold = Defaults[.idleThreshold]
            idleDetector.detectsReading = Defaults[.smartIdleReadingDetection]
            enabled.append(idleDetector)
        }
        enabled.append(screenLockDetector)
        return enabled
    }

    func stop() {
        for detector in detectors { detector.stop() }
        detectors.removeAll()
        cancellables.removeAll()
        cooldownTimer?.invalidate()
        cooldownTimer = nil
        isPaused = false
        activityStack.removeAll()
        detectedActivities.removeAll()
        watchingEndedAt = .distantPast
        timerService.cancelIdle()
        ignoredForSession.removeAll()
        appState.currentActivity = nil
    }

    func ignoreActivityForSession(_ type: ActivityType) {
        ignoredForSession.insert(type)
        log.info("Ignoring \(type.rawValue) until next break")
        activityStack.removeAll { $0.type == type }
        updateIdlePeriod()
        updateState()
    }

    /// A new work cycle began: stop ignoring activities, and pause again if any is still going on.
    func resetIgnoredActivities() {
        ignoredForSession.removeAll()
        for activity in detectedActivities.values where !activityStack.contains(where: { $0.type == activity.type }) {
            activityStack.append(activity)
        }
        updateIdlePeriod()
        updateState()
    }

    private func addDetector(_ detector: ActivityDetector) {
        detectors.append(detector)
        detector.start()
        detector.activityPublisher
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] activity in
                self?.handleDetectorUpdate(from: detector, activity: activity)
            }
            .store(in: &cancellables)
    }

    private func handleDetectorUpdate(from detector: ActivityDetector, activity: DetectedActivity?) {
        let type = detector.activityType
        if type.isWatchedWithoutInput && activity == nil && detectedActivities[ObjectIdentifier(detector)] != nil {
            watchingEndedAt = Date()
        }
        detectedActivities[ObjectIdentifier(detector)] = activity
        // Mic and camera both report .meeting: it's only over once neither is active.
        let activity = activity ?? detectedActivities.values.first { $0.type == type }
        activityStack.removeAll { $0.type == type }

        if let activity, !ignoredForSession.contains(type) {
            activityStack.append(activity)
            eventBus.send(AppEvent.activityDetected(activity))
        } else {
            eventBus.send(AppEvent.activityCleared(type))
        }

        updateIdlePeriod()
        // Someone who just came back is ready to work, so the cooldown would only delay the timer.
        updateState(skipCooldown: activity == nil && (type == .idle || type == .screenLock))
    }

    /// Keep the timer service informed about when the user is away rather than just watching.
    private func updateIdlePeriod() {
        guard let idle = detectedActivities.values.first(where: { $0.type == .idle }) else {
            timerService.endIdle()
            return
        }
        if ignoredForSession.contains(.idle) || detectedActivities.values.contains(where: { $0.type.isWatchedWithoutInput }) {
            timerService.cancelIdle()
        } else {
            timerService.beginIdle(since: max(idle.startedAt, watchingEndedAt))
        }
    }

    /// Activity priority: higher = more specific / better UX label
    private func priority(of type: ActivityType) -> Int {
        switch type {
        case .videoPlayback: return 100  // most specific — "Video" beats "Fullscreen"
        case .meeting:       return 90
        case .calendarEvent: return 85
        case .gaming:        return 80
        case .deepFocusApp:  return 75
        case .fullscreen:    return 30   // least specific — often a side-effect of video/game
        case .idle:          return 20
        case .screenLock:    return 10
        }
    }

    private func updateState(skipCooldown: Bool = false) {
        // Show the highest-priority activity (Video > Meeting > Gaming > Fullscreen > ...)
        appState.currentActivity = activityStack.max(by: { priority(of: $0.type) < priority(of: $1.type) })

        let anyActive = !activityStack.isEmpty

        log.info("Activities: [\(self.activityStack.map { $0.type.rawValue }.joined(separator: ", "))] | paused=\(self.isPaused)")

        if anyActive && appState.isWorking {
            if timerService.isInPreBreakPhase {
                log.info("Skipping pause — timer is in pre-break phase")
                return
            }
            cooldownTimer?.invalidate()
            cooldownTimer = nil
            isPaused = true
            let reason = activityStack.last!
            log.info("Pausing timer — \(reason.type.rawValue): \(reason.appName ?? "unknown")")
            timerService.pause(reason: reason.type == .idle ? .idle : .smartPause(detector: reason.type.rawValue))
        } else if anyActive && isPaused {
            // Activity re-triggered during cooldown — DON'T cancel the cooldown.
            // Let the cooldown timer fire and check actual state at that point.
            // This prevents oscillating detectors (e.g., Fullscreen flicker) from
            // permanently blocking resume.
            log.info("Activity during cooldown — cooldown continues")
        } else if !anyActive && isPaused && skipCooldown {
            cooldownTimer?.invalidate()
            cooldownTimer = nil
            isPaused = false
            timerService.resume()
        } else if !anyActive && isPaused {
            // Only start a NEW cooldown if one isn't already running
            if cooldownTimer == nil {
                log.info("All activities cleared — starting \(self.cooldownDuration)s cooldown")
                let timer = Timer(timeInterval: cooldownDuration, repeats: false) { [weak self] _ in
                    guard let self, self.isPaused else { return }
                    // Check if activities are STILL clear when cooldown fires
                    if self.activityStack.isEmpty {
                        self.log.info("Cooldown expired, no active activities — resuming timer")
                        self.isPaused = false
                        self.timerService.resume()
                    } else {
                        // Activities came back — start a new cooldown
                        self.log.info("Cooldown expired but activities active — waiting")
                        self.cooldownTimer = nil
                    }
                }
                // Must use .common mode — ensures timer fires during menu tracking etc.
                RunLoop.main.add(timer, forMode: .common)
                cooldownTimer = timer
            }
        }
    }
}
