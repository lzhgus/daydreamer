// Daydreamer/Modules/SmartPause/GameDetector.swift
import AppKit
import Combine
import os.log

final class GameDetector: ActivityDetector {
    let activityType: ActivityType = .gaming
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> {
        $currentActivity.eraseToAnyPublisher()
    }

    @Published private var currentActivity: DetectedActivity?
    private var timer: Timer?
    private let log = Logger(subsystem: "com.awesomemacapp.daydreamer", category: "GameDetector")

    private let gameCategoryPrefixes: Set<String> = [
        "public.app-category.action-games",
        "public.app-category.adventure-games",
        "public.app-category.arcade-games",
        "public.app-category.board-games",
        "public.app-category.card-games",
        "public.app-category.casino-games",
        "public.app-category.dice-games",
        "public.app-category.educational-games",
        "public.app-category.family-games",
        "public.app-category.kids-games",
        "public.app-category.music-games",
        "public.app-category.puzzle-games",
        "public.app-category.racing-games",
        "public.app-category.role-playing-games",
        "public.app-category.simulation-games",
        "public.app-category.sports-games",
        "public.app-category.strategy-games",
        "public.app-category.trivia-games",
        "public.app-category.word-games",
        "public.app-category.games",
    ]

    func start() {
        checkNow()
        timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.checkNow()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        currentActivity = nil
    }

    private func checkNow() {
        guard let frontApp = NSWorkspace.shared.frontmostApplication,
              let bundleURL = frontApp.bundleURL,
              let bundle = Bundle(url: bundleURL),
              let category = bundle.infoDictionary?["LSApplicationCategoryType"] as? String,
              gameCategoryPrefixes.contains(category),
              isAppFullscreen(frontApp)
        else {
            if currentActivity != nil {
                log.info("Game detection cleared")
                currentActivity = nil
            }
            return
        }
        let appName = frontApp.localizedName ?? L10n.string("Unknown")
        if currentActivity == nil {
            log.info("Game detected: \(appName)")
            currentActivity = DetectedActivity(type: .gaming, appName: appName, startedAt: Date())
        }
    }

    private func isAppFullscreen(_ app: NSRunningApplication) -> Bool {
        let pid = app.processIdentifier
        let options = CGWindowListOption([.optionOnScreenOnly, .excludeDesktopElements])
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]],
              let mainScreen = NSScreen.main else { return false }
        let screenFrame = mainScreen.frame
        for info in windowList {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID == pid,
                  let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  let bounds = info[kCGWindowBounds as String] as? [String: Any],
                  let width = bounds["Width"] as? Double,
                  let height = bounds["Height"] as? Double
            else { continue }
            if width >= screenFrame.width * 0.99 && height >= screenFrame.height * 0.99 {
                return true
            }
        }
        return false
    }
}
