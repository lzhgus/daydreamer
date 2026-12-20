import Foundation
import CoreMediaIO
import AVFoundation
import Combine
import os.log

final class CameraDetector: ActivityDetector {
    @Published private(set) var isActive = false
    let activityType: ActivityType = .meeting
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> {
        $currentActivity.eraseToAnyPublisher()
    }
    @Published private var currentActivity: DetectedActivity?
    /// Safety net in case a hardware notification is missed.
    private var reconcileTimer: Timer?
    private lazy var listeners = HardwareListeners(register: HardwareListeners.coreMediaIO) { [weak self] in self?.checkNow() }
    private let log = Logger(subsystem: "com.awesomemacapp.daydreamer", category: "CameraDetector")

    /// UIDs of physical cameras discovered via AVFoundation. Virtual cameras are excluded.
    private var physicalCameraUIDs = Set<String>()

    func start() {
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

    /// Use AVFoundation discovery session to identify physical cameras.
    /// Only built-in + external (non-virtual) device types are included.
    private func discoverPhysicalCameras() {
        let deviceTypes: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external]
        let session = AVCaptureDevice.DiscoverySession(
            deviceTypes: deviceTypes,
            mediaType: .video,
            position: .unspecified
        )
        let uids = Set(session.devices.map { $0.uniqueID })
        guard uids != physicalCameraUIDs else { return }
        physicalCameraUIDs = uids
        for device in session.devices {
            log.info("Physical camera: \(device.localizedName) | uid=\(device.uniqueID) | model=\(device.modelID)")
        }
    }

    private func checkNow() {
        discoverPhysicalCameras() // cameras come and go
        let cameras = allCMIODevices().filter { physicalCameraUIDs.contains(deviceUID($0)) }
        var watched: Set = [HardwareProperty(object: CMIOObjectID(kCMIOObjectSystemObject), selector: UInt32(kCMIOHardwarePropertyDevices))]
        watched.formUnion(cameras.map {
            HardwareProperty(object: $0, selector: UInt32(kCMIODevicePropertyDeviceIsRunningSomewhere))
        })
        listeners.watch(watched)

        let wasActive = isActive
        isActive = cameras.contains(where: isDeviceRunning)
        if isActive && currentActivity == nil {
            currentActivity = DetectedActivity(type: .meeting, appName: nil, startedAt: Date())
        } else if !isActive && currentActivity != nil {
            currentActivity = nil
        }
        if isActive != wasActive {
            log.info("Camera detector state changed: \(self.isActive ? "ACTIVE" : "inactive")")
        }
    }

    private func allCMIODevices() -> [CMIODeviceID] {
        var propertyAddress = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &propertyAddress, 0, nil, &dataSize) == kCMIOHardwareNoError else { return [] }
        let deviceCount = Int(dataSize) / MemoryLayout<CMIODeviceID>.size
        guard deviceCount > 0 else { return [] }
        var devices = [CMIODeviceID](repeating: 0, count: deviceCount)
        var dataUsed: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &propertyAddress, 0, nil, dataSize, &dataUsed, &devices) == kCMIOHardwareNoError else { return [] }
        return devices
    }

    private func deviceUID(_ deviceID: CMIODeviceID) -> String {
        var propertyAddress = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceUID),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(deviceID, &propertyAddress, 0, nil, &dataSize) == kCMIOHardwareNoError,
              dataSize > 0 else { return "" }
        var uid: Unmanaged<CFString>?
        var dataUsed: UInt32 = 0
        guard CMIOObjectGetPropertyData(deviceID, &propertyAddress, 0, nil, UInt32(MemoryLayout<CFString>.size), &dataUsed, &uid) == kCMIOHardwareNoError,
              let uidRef = uid else { return "" }
        return uidRef.takeRetainedValue() as String
    }

    private func isDeviceRunning(_ deviceID: CMIODeviceID) -> Bool {
        var propertyAddress = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var isRunning: UInt32 = 0
        let dataSize = UInt32(MemoryLayout<UInt32>.size)
        var dataUsed: UInt32 = 0
        guard CMIOObjectGetPropertyData(deviceID, &propertyAddress, 0, nil, dataSize, &dataUsed, &isRunning) == kCMIOHardwareNoError else { return false }
        return isRunning != 0
    }
}
