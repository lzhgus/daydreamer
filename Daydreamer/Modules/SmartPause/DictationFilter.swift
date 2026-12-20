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

    /// Matches the app itself and its helper processes (e.g. "app.spokenly.helper").
    static func isDictationApp(_ bundleID: String, userBundleIDs: [String] = []) -> Bool {
        let id = bundleID.lowercased()
        return builtInBundleIDs.union(userBundleIDs).contains {
            let app = $0.lowercased()
            return !app.isEmpty && (id == app || id.hasPrefix(app + "."))
        }
    }

    /// Whether a running microphone means a call. `recordingBundleIDs` are the processes
    /// using audio input; nil elements have no bundle ID, and a nil list means it's unknown.
    static func isMeeting(recordingBundleIDs: [String?]?, userBundleIDs: [String] = []) -> Bool {
        guard let recordingBundleIDs else { return true }
        return recordingBundleIDs.contains { bundleID in
            guard let bundleID else { return true }
            return !isDictationApp(bundleID, userBundleIDs: userBundleIDs)
        }
    }
}
