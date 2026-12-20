import AppKit
import ApplicationServices
import Combine

final class WindowTracker {
    struct FocusedWindow {
        let pid: pid_t
        let bundleIdentifier: String?
        let frame: CGRect?
        let windowLevel: Int
    }

    let focusedWindowChanged = PassthroughSubject<FocusedWindow?, Never>()

    private var axObserver: AXObserver?
    private var currentApp: NSRunningApplication?
    private var currentElement: AXUIElement?
    private var workspaceObservers: [Any] = []
    private var isRunning = false

    func start() {
        guard !isRunning else { return }
        isRunning = true
        let nc = NSWorkspace.shared.notificationCenter

        let activateObs = nc.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] notif in
            guard let app = notif.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.handleAppActivated(app)
        }
        workspaceObservers.append(activateObs)

        // Do NOT observe didDeactivateApplicationNotification —
        // it fires between app switches and would incorrectly clear dimming.
        // Desktop focus is detected via Finder activation with no focused window.

        if let frontApp = NSWorkspace.shared.frontmostApplication {
            handleAppActivated(frontApp)
        }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        removeAXObserver()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        currentApp = nil
        currentElement = nil
    }

    private func handleAppActivated(_ app: NSRunningApplication) {
        currentApp = app
        removeAXObserver()
        setupAXObserver(for: app.processIdentifier)
        publishCurrentFocus()
    }

    private func setupAXObserver(for pid: pid_t) {
        var observer: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            let tracker = Unmanaged<WindowTracker>.fromOpaque(refcon).takeUnretainedValue()
            DispatchQueue.main.async { tracker.publishCurrentFocus() }
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return }
        let appElement = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for notif in [kAXFocusedWindowChangedNotification, kAXWindowMovedNotification, kAXWindowResizedNotification, kAXMainWindowChangedNotification] as [CFString] {
            AXObserverAddNotification(observer, appElement, notif, refcon)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        self.axObserver = observer
        self.currentElement = appElement
    }

    private func removeAXObserver() {
        if let observer = axObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        }
        axObserver = nil
    }

    private func publishCurrentFocus() {
        guard let app = currentApp else { focusedWindowChanged.send(nil); return }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        var focusedValue: AnyObject?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &focusedValue) == .success else {
            // App has no focused window (e.g., Finder with desktop, or app with all windows minimized)
            focusedWindowChanged.send(nil)
            return
        }
        let windowElement = focusedValue as! AXUIElement
        let frame = windowFrame(from: windowElement)
        focusedWindowChanged.send(FocusedWindow(pid: app.processIdentifier, bundleIdentifier: app.bundleIdentifier, frame: frame, windowLevel: 0))
    }

    private func windowFrame(from element: AXUIElement) -> CGRect? {
        var positionValue: AnyObject?
        var sizeValue: AnyObject?
        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeValue) == .success else { return nil }
        var position = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(positionValue as! AXValue, .cgPoint, &position)
        AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        return CGRect(origin: position, size: size)
    }
}
