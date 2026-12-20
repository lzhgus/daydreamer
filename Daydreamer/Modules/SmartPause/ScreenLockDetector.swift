// Daydreamer/Modules/SmartPause/ScreenLockDetector.swift
import Foundation
import Combine
import os.log

final class ScreenLockDetector: ActivityDetector {
    let activityType: ActivityType = .screenLock
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> {
        $currentActivity.eraseToAnyPublisher()
    }

    @Published private var currentActivity: DetectedActivity?
    private var lockObserver: Any?
    private var unlockObserver: Any?
    private let log = Logger(subsystem: "com.awesomemacapp.daydreamer", category: "ScreenLock")

    func start() {
        lockObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.log.info("Screen locked")
            self?.currentActivity = DetectedActivity(type: .screenLock, appName: nil, startedAt: Date())
        }
        unlockObserver = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.log.info("Screen unlocked")
            self?.currentActivity = nil
        }
    }

    func stop() {
        if let obs = lockObserver { DistributedNotificationCenter.default().removeObserver(obs) }
        if let obs = unlockObserver { DistributedNotificationCenter.default().removeObserver(obs) }
        lockObserver = nil
        unlockObserver = nil
        currentActivity = nil
    }
}
