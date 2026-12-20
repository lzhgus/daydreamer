import AppKit
import Combine
import os.log

final class FullscreenDetector: ActivityDetector {
    @Published private(set) var isActive = false
    let activityType: ActivityType = .fullscreen
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> {
        $currentActivity.eraseToAnyPublisher()
    }
    @Published private var currentActivity: DetectedActivity?
    private var timer: Timer?
    private let log = Logger(subsystem: "com.awesomemacapp.daydreamer", category: "FullscreenDetector")

    /// Debounce: require this many consecutive same-state polls before changing.
    /// At 3s polling interval, 2 = 6 seconds of stable state required.
    private let requiredConsecutive = 2
    private var consecutiveFullscreen = 0
    private var consecutiveNotFullscreen = 0

    /// Our own bundle ID — never pause for our own windows
    private let ownBundleID = Bundle.main.bundleIdentifier ?? "com.awesomemacapp.daydreamer"

    func start() {
        consecutiveFullscreen = 0
        consecutiveNotFullscreen = 0
        checkNow()
        timer = Timer.scheduledTimer(withTimeInterval: 3.0, repeats: true) { [weak self] _ in
            self?.checkNow()
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isActive = false
        currentActivity = nil
        consecutiveFullscreen = 0
        consecutiveNotFullscreen = 0
    }

    private func checkNow() {
        let rawFullscreen = isFrontmostAppFullscreen()

        // Debounce: only change state after consecutive consistent readings
        if rawFullscreen {
            consecutiveFullscreen += 1
            consecutiveNotFullscreen = 0
        } else {
            consecutiveNotFullscreen += 1
            consecutiveFullscreen = 0
        }

        if consecutiveFullscreen >= requiredConsecutive && !isActive {
            isActive = true
            let appName = NSWorkspace.shared.frontmostApplication?.localizedName
            log.info("Fullscreen detected: \(appName ?? "unknown") (after \(self.requiredConsecutive) consecutive checks)")
            currentActivity = DetectedActivity(type: .fullscreen, appName: appName, startedAt: Date())
        } else if consecutiveNotFullscreen >= requiredConsecutive && isActive {
            log.info("Fullscreen cleared (after \(self.requiredConsecutive) consecutive checks)")
            isActive = false
            currentActivity = nil
        }
    }

    private func isFrontmostAppFullscreen() -> Bool {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return false }

        // Never detect our own app as fullscreen
        if frontApp.bundleIdentifier == ownBundleID { return false }
        return Self.isFullscreen(frontApp)
    }

    /// Whether the app has a window covering the whole main screen. Needs no permission.
    static func isFullscreen(_ app: NSRunningApplication) -> Bool {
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
                  let _ = bounds["X"] as? Double,
                  let y = bounds["Y"] as? Double,
                  let width = bounds["Width"] as? Double,
                  let height = bounds["Height"] as? Double
            else { continue }
            // True macOS fullscreen: window covers the ENTIRE screen including menu bar.
            // The window starts at Y=0 (top of screen) and matches full screen dimensions.
            // A maximized window starts below the menu bar (Y ≈ 25-37px) and doesn't qualify.
            let coversFullWidth = width >= screenFrame.width * 0.99
            let coversFullHeight = height >= screenFrame.height * 0.99
            let startsAtTop = y < 5  // small margin for rounding
            if coversFullWidth && coversFullHeight && startsAtTop {
                return true
            }
        }
        return false
    }
}
