// Daydreamer/Modules/SmartPause/VideoPlaybackDetector.swift
import Foundation
import Combine
import AppKit
import IOKit.pwr_mgt
import os.log

final class VideoPlaybackDetector: ActivityDetector {
    let activityType: ActivityType = .videoPlayback
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> {
        $currentActivity.eraseToAnyPublisher()
    }

    @Published private var currentActivity: DetectedActivity?
    private var timer: Timer?
    private let log = Logger(subsystem: "com.awesomemacapp.daydreamer", category: "VideoPlayback")
    private var hasLoggedOnce = false

    /// Bundle IDs to ignore (our own app, system daemons).
    private static let ignoredBundleIDs: Set<String> = [
        "com.awesomemacapp.daydreamer",
        "com.apple.finder",
        "com.apple.loginwindow",
        "com.apple.dock",
        "com.apple.WindowManager",
    ]

    /// Music players and video editors keep the display awake without the user watching a video.
    /// Matched by prefix to cover editions, yearly versions and helpers.
    private static let nonVideoBundleIDPrefixes = [
        "com.apple.Music",
        "com.spotify.client",
        "com.apple.FinalCut",
        "com.blackmagic-design.DaVinciResolve",
        "com.adobe.PremierePro",
    ]

    static func isNonVideoApp(_ bundleID: String) -> Bool {
        nonVideoBundleIDPrefixes.contains { bundleID.lowercased().hasPrefix($0.lowercased()) }
    }

    /// Assertion types that indicate display-preventing activity (video playback).
    private static let videoAssertionTypes: Set<String> = [
        "PreventUserIdleDisplaySleep",
        "NoDisplaySleepAssertion",
        "PreventDisplaySleep",
        "NoDisplaySleep",
    ]

    /// System process names that always hold assertions (not video).
    private static let ignoredProcessNames: Set<String> = [
        "powerd", "bluetoothd", "WindowServer", "coreaudiod",
        "sharingd", "rapportd", "AMPDeviceDiscoveryAgent",
        "loginwindow", "Dock", "Finder",
    ]

    /// Browsers and video players: trusted whatever they call their assertion.
    private static let videoAppBundleIDPrefixes = [
        "com.apple.Safari", "com.apple.WebKit", "com.google.Chrome", "org.chromium.Chromium",
        "company.thebrowser", "org.mozilla.", "com.brave.Browser", "com.microsoft.edgemac",
        "com.colliderli.iina", "org.videolan.vlc", "com.apple.QuickTimePlayer", "com.apple.TV",
        "com.firecore.infuse", "io.mpv", "tv.plex.",
    ].map { $0.lowercased() }

    /// The same apps by process name, for processes without a bundle ID (e.g. mpv from Homebrew).
    private static let videoAppProcessNames: Set<String> = [
        "safari", "google chrome", "chromium", "arc", "dia", "firefox", "brave browser", "microsoft edge",
        "iina", "vlc", "quicktime player", "tv", "infuse", "mpv", "plex",
    ]

    /// Tools that keep the display awake on purpose. Matched against the start of every word of the
    /// process name and bundle ID, e.g. "Amphetamine Helper" or "com.if.Amphetamine".
    private static let keepAwakeTools = [
        "caffeinate", "mole", "amphetamine", "caffeine", "keepingyouawake", "lungo", "owly", "jiggler",
        "wimoweh", "theine", "pmset", "nosleep", "screensaverengine",
    ]

    /// Assertion names that give away a keep-awake tool missing from the list above.
    private static let keepAwakeAssertionKeywords = [
        "keep screen on", "keep awake", "stay awake", "keep display awake", "caffeinate", "amphetamine",
        "prevent user idle", "art mode",
    ]

    /// Whether a power assertion means the user is watching a video, rather than just keeping the display on.
    static func isVideoAssertion(assertionType: String, assertionName: String?, processName: String, bundleID: String?) -> Bool {
        let bundleID = bundleID ?? ""
        guard videoAssertionTypes.contains(assertionType),
              !ignoredProcessNames.contains(processName),
              !ignoredBundleIDs.contains(bundleID),
              !isNonVideoApp(bundleID) else { return false }

        let process = processName.lowercased()
        let bundle = bundleID.lowercased()
        if videoAppProcessNames.contains(process) || videoAppBundleIDPrefixes.contains(where: bundle.hasPrefix) {
            return true
        }

        let words = "\(process) \(bundle)".split { !$0.isLetter && !$0.isNumber }
        if words.contains(where: { word in keepAwakeTools.contains { word.hasPrefix($0) } }) { return false }

        let name = assertionName?.lowercased() ?? ""
        return !keepAwakeAssertionKeywords.contains { name.contains($0) }
    }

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
        let wasActive = currentActivity != nil

        if let app = findVideoPlaybackApp() {
            if currentActivity == nil || currentActivity?.appName != app {
                log.info("Video playback detected: \(app)")
                currentActivity = DetectedActivity(
                    type: .videoPlayback,
                    appName: app,
                    startedAt: currentActivity?.startedAt ?? Date()
                )
            }
        } else {
            if wasActive {
                log.info("Video playback ended")
            }
            currentActivity = nil
        }
    }

    /// Query IOKit for processes holding display-sleep-preventing assertions.
    /// IOPMCopyAssertionsByProcess returns {PID(NSNumber): [AssertionDict]}.
    private func findVideoPlaybackApp() -> String? {
        var rawDict: Unmanaged<CFDictionary>?
        let result = IOPMCopyAssertionsByProcess(&rawDict)
        guard result == kIOReturnSuccess, let cfDict = rawDict?.takeRetainedValue() else {
            if !hasLoggedOnce { log.warning("IOPMCopyAssertionsByProcess failed: \(result)") }
            return nil
        }

        // Bridge to NSDictionary for flexible key handling (keys can be NSNumber PIDs)
        let nsDict = cfDict as NSDictionary

        // Log once for debugging
        if !hasLoggedOnce {
            hasLoggedOnce = true
            for (key, value) in nsDict {
                guard let assertions = value as? [[String: Any]] else { continue }
                for assertion in assertions {
                    let aType = assertion["AssertionTrueType"] as? String
                        ?? assertion["AssertType"] as? String
                        ?? "unknown"
                    let name = assertion["Process Name"] as? String ?? "\(key)"
                    log.info("Assertion: pid=\(String(describing: key)) name=\(name) type=\(aType)")
                }
            }
        }

        for (key, value) in nsDict {
            guard let assertions = value as? [[String: Any]] else { continue }

            for assertion in assertions {
                let assertionType = assertion["AssertionTrueType"] as? String
                    ?? assertion["AssertType"] as? String
                    ?? ""

                // Get process name from assertion dict
                let processName = assertion["Process Name"] as? String ?? "\(key)"

                // Resolve PID to NSRunningApplication for app name + bundle ID
                let pid: pid_t
                if let pidNum = key as? NSNumber {
                    pid = pid_t(pidNum.int32Value)
                } else if let pidFromAssertion = assertion["AssertPID"] as? pid_t {
                    pid = pidFromAssertion
                } else {
                    continue
                }

                let app = NSRunningApplication(processIdentifier: pid)
                guard Self.isVideoAssertion(
                    assertionType: assertionType,
                    assertionName: assertion["AssertName"] as? String,
                    processName: processName,
                    bundleID: app?.bundleIdentifier
                ) else { continue }
                return app?.localizedName ?? processName
            }
        }
        return nil
    }
}
