// Daydreamer/Modules/SmartPause/AudioProcessWatcher.swift
import Foundation
import AppKit
import CoreAudio
import Defaults

/// Identifies which process is currently using audio input devices.
final class AudioProcessWatcher {
    /// The HAL's list of audio clients. Empty where it isn't supported (before macOS 14.2).
    static let processList = HardwareProperty(object: AudioObjectID(kAudioObjectSystemObject), selector: kAudioHardwarePropertyProcessObjectList)

    static func isRunningInput(_ process: AudioObjectID) -> HardwareProperty {
        HardwareProperty(object: process, selector: kAudioProcessPropertyIsRunningInput)
    }

    func audioProcesses() -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(
            mSelector: Self.processList.selector, mScope: Self.processList.scope, mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(Self.processList.object, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(Self.processList.object, &address, 0, nil, &size, &processes) == noErr else { return [] }
        return Array(processes.prefix(Int(size) / MemoryLayout<AudioObjectID>.size)) // it may have shrunk in between
    }

    /// Bundle IDs of the given processes that are using audio input, nil for ones without a
    /// bundle. The whole result is nil when the system doesn't list processes.
    func recordingBundleIDs(among processes: [AudioObjectID]) -> [String?]? {
        processes.isEmpty ? nil : processes.filter(isRecording).map(bundleID)
    }

    private func isRecording(_ process: AudioObjectID) -> Bool {
        let property = Self.isRunningInput(process)
        var address = AudioObjectPropertyAddress(mSelector: property.selector, mScope: property.scope, mElement: kAudioObjectPropertyElementMain)
        var isRunning: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(process, &address, 0, nil, &size, &isRunning) == noErr && isRunning != 0
    }

    private func bundleID(of process: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<CFString?>.size)
        guard AudioObjectGetPropertyData(process, &address, 0, nil, &size, &value) == noErr,
              let id = value?.takeRetainedValue() as String?, !id.isEmpty else { return nil }
        return id
    }

    struct ActiveProcess {
        let pid: pid_t
        let name: String
        let bundleID: String?
    }

    /// Find the app using audio input: the recording process if the system reports one,
    /// otherwise a running known meeting app, otherwise the frontmost app.
    func findActiveMicProcess(recordingBundleIDs: [String?]?) -> ActiveProcess? {
        for id in (recordingBundleIDs ?? []).compactMap({ $0 }) where !DictationFilter.isDictationApp(id, userBundleIDs: Defaults[.dictationAppBundleIDs]) {
            // Browsers and Electron apps record from a helper, e.g. "com.google.Chrome.helper".
            let app = NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular }
                .first { app in app.bundleIdentifier.map { id == $0 || id.hasPrefix($0 + ".") } ?? false }
            if let app {
                return ActiveProcess(pid: app.processIdentifier, name: app.localizedName ?? L10n.string("Unknown"), bundleID: app.bundleIdentifier)
            }
        }

        let knownMeetingBundleIDs: Set<String> = [
            "us.zoom.xos",
            "com.microsoft.teams",
            "com.microsoft.teams2",
            "com.apple.FaceTime",
            "com.google.Chrome",
            "com.brave.Browser",
            "com.apple.Safari",
            "com.tinyspeck.slackmacgap",
            "com.skype.skype",
            "com.cisco.webexmeetingsapp",
            "com.discord.Discord",
            "com.hnc.Discord",
            "com.loom.desktop",
        ]

        let runningApps = NSWorkspace.shared.runningApplications
        for app in runningApps {
            guard let bundleID = app.bundleIdentifier,
                  knownMeetingBundleIDs.contains(bundleID),
                  !app.isTerminated
            else { continue }
            return ActiveProcess(
                pid: app.processIdentifier,
                name: app.localizedName ?? L10n.string("Unknown"),
                bundleID: bundleID
            )
        }

        if let front = NSWorkspace.shared.frontmostApplication {
            return ActiveProcess(
                pid: front.processIdentifier,
                name: front.localizedName ?? L10n.string("Unknown"),
                bundleID: front.bundleIdentifier
            )
        }
        return nil
    }
}
