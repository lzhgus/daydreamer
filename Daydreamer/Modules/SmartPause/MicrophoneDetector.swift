// Daydreamer/Modules/SmartPause/MicrophoneDetector.swift
import AppKit
import CoreAudio
import Combine
import Defaults
import os.log

final class MicrophoneDetector: ActivityDetector {
    let activityType: ActivityType = .meeting
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> {
        $currentActivity.eraseToAnyPublisher()
    }

    @Published private(set) var isActive = false
    @Published private var currentActivity: DetectedActivity?
    /// Safety net in case a hardware notification is missed.
    private var reconcileTimer: Timer?
    private lazy var listeners = HardwareListeners(register: HardwareListeners.coreAudio) { [weak self] in self?.checkNow() }
    private let processWatcher = AudioProcessWatcher()
    private let log = Logger(subsystem: "com.awesomemacapp.daydreamer", category: "MicrophoneDetector")

    func start() {
        logAllDevices()
        listeners.isEnabled = true
        checkNow()
        let timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.checkNow()
        }
        timer.tolerance = 5
        reconcileTimer = timer
    }

    func stop() {
        listeners.isEnabled = false
        reconcileTimer?.invalidate()
        reconcileTimer = nil
        isActive = false
        currentActivity = nil
    }

    private func checkNow() {
        let devices = allAudioDevices()
        let microphones = devices.filter { hasInputStreams($0) && !isVirtualDevice($0) }
        let processes = processWatcher.audioProcesses()
        var watched: Set = [
            HardwareProperty(object: AudioObjectID(kAudioObjectSystemObject), selector: kAudioHardwarePropertyDevices),
            AudioProcessWatcher.processList,
        ]
        watched.formUnion(microphones.map {
            HardwareProperty(object: $0, selector: kAudioDevicePropertyDeviceIsRunningSomewhere, scope: kAudioObjectPropertyScopeInput)
        })
        // Processes too, since a call can join while dictation already has the microphone on.
        watched.formUnion(processes.map(AudioProcessWatcher.isRunningInput))
        listeners.watch(watched)

        var inMeeting = false
        var appName: String?
        if microphones.contains(where: isDeviceRunning) {
            if let recording = processWatcher.recordingBundleIDs(among: processes) {
                let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
                let calling = DictationFilter.callingApps(
                    recordingBundleIDs: recording, regularAppBundleIDs: apps.compactMap(\.bundleIdentifier),
                    userBundleIDs: Defaults[.dictationAppBundleIDs]
                )
                inMeeting = !calling.isEmpty
                appName = calling.first.flatMap { id in apps.first { $0.bundleIdentifier == id }?.localizedName }
            } else {
                inMeeting = true // before macOS 14.2, the system doesn't say who is recording
            }
        }

        let wasActive = isActive
        isActive = inMeeting
        if inMeeting {
            if currentActivity == nil || currentActivity?.appName != appName {
                log.info("Microphone active — app: \(appName ?? "unknown")")
                currentActivity = DetectedActivity(
                    type: .meeting,
                    appName: appName,
                    startedAt: Date()
                )
            }
        } else {
            if wasActive {
                log.info("Microphone inactive")
            }
            currentActivity = nil
        }
    }

    private func logAllDevices() {
        let devices = allAudioDevices()
        for id in devices {
            guard hasInputStreams(id) else { continue }
            let name = deviceName(id)
            let transport = transportType(id)
            let virtual = isVirtualDevice(id)
            let running = isDeviceRunning(id)
            log.info("Mic device: \(name) | transport=\(transport) | virtual=\(virtual) | running=\(running)")
        }
    }

    private func allAudioDevices() -> [AudioDeviceID] {
        var propertyAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &propertyAddress, 0, nil, &dataSize) == noErr else { return [] }
        let deviceCount = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        guard deviceCount > 0 else { return [] }
        var devices = [AudioDeviceID](repeating: 0, count: deviceCount)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &propertyAddress, 0, nil, &dataSize, &devices) == noErr else { return [] }
        return devices
    }

    private func hasInputStreams(_ deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var dataSize: UInt32 = 0
        return AudioObjectGetPropertyDataSize(deviceID, &addr, 0, nil, &dataSize) == noErr && dataSize > 0
    }

    private func isVirtualDevice(_ deviceID: AudioDeviceID) -> Bool {
        let transport = rawTransportType(deviceID)
        let kVirtual: UInt32 = 0x76697274
        let kAggregate: UInt32 = 0x67727570
        return transport == kVirtual || transport == kAggregate
    }

    private func rawTransportType(_ deviceID: AudioDeviceID) -> UInt32 {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var transportType: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &dataSize, &transportType) == noErr else { return 0 }
        return transportType
    }

    private func transportType(_ deviceID: AudioDeviceID) -> String {
        let raw = rawTransportType(deviceID)
        let bytes = withUnsafeBytes(of: raw.bigEndian) { Array($0) }
        let str = String(bytes: bytes, encoding: .ascii) ?? "????"
        return str.trimmingCharacters(in: .whitespaces)
    }

    private func deviceName(_ deviceID: AudioDeviceID) -> String {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var dataSize = UInt32(MemoryLayout<CFString>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &dataSize, &name) == noErr,
              let nameRef = name else { return "Unknown" }
        return nameRef.takeRetainedValue() as String
    }

    private func isDeviceRunning(_ deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere, mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var isRunning: UInt32 = 0
        var dataSize = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &dataSize, &isRunning) == noErr && isRunning != 0
    }
}
