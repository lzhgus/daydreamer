import Foundation

/// Tells voice typing apart from calls, so dictating doesn't pause the timer.
enum DictationFilter {
    static let builtInBundleIDs: Set<String> = [
        "com.electron.wispr-flow",
        "com.superduper.superwhisper",
        "com.prakashjoshipax.VoiceInk",
        "com.goodsnooze.MacWhisper",
        "com.electron.aqua-voice",
        "app.spokenly",
        "now.typeless.desktop",
        // macOS Dictation and Siri
        "com.apple.CoreSpeech",
        "com.apple.corespeechd",
        "com.apple.corespeechd_system",
    ]

    /// Processes that record for an app without being named after it.
    static let recorderOwners: [String: String] = [
        "com.apple.WebKit": "com.apple.Safari",
        "org.mozilla.plugincontainer": "org.mozilla.firefox",
    ]

    static func isDictationApp(_ bundleID: String, userBundleIDs: [String] = []) -> Bool {
        builtInBundleIDs.union(userBundleIDs).contains { belongs(bundleID, to: $0) }
    }

    /// The apps on a call: the regular apps (the ones in the Dock) that the processes using audio input
    /// belong to. Background services, such as a system audio tap, and processes without a bundle ID
    /// can't be on a call.
    static func callingApps(recordingBundleIDs: [String?], regularAppBundleIDs: [String], userBundleIDs: [String] = []) -> [String] {
        recordingBundleIDs.compactMap { id in
            guard let id, !isDictationApp(id, userBundleIDs: userBundleIDs) else { return nil }
            let owner = recorderOwners.first { belongs(id, to: $0.key) }?.value
            return regularAppBundleIDs.first { belongs(id, to: $0) || $0 == owner }
        }
    }

    /// The app itself or one of its helper processes (e.g. "app.spokenly.helper").
    private static func belongs(_ bundleID: String, to app: String) -> Bool {
        let id = bundleID.lowercased()
        let app = app.lowercased()
        return !app.isEmpty && (id == app || id.hasPrefix(app + "."))
    }
}
