// Daydreamer/Modules/SmartPause/AudioProcessWatcher.swift
import Foundation
import CoreAudio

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
}
