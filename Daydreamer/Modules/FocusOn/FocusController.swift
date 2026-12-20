import AppKit
import Combine
import Defaults

final class FocusController {
    private(set) var isEnabled = false
    private let appState: AppState
    private let windowTracker = WindowTracker()
    private let overlayManager = DimOverlayManager()
    private var cancellables = Set<AnyCancellable>()
    private var repositionTimer: Timer?

    init(appState: AppState) {
        self.appState = appState
    }

    func enable() {
        guard !isEnabled else { return }
        isEnabled = true
        appState.focusOnEnabled = true
        overlayManager.primaryScreenOnly = Defaults[.focusMultiMonitor] == .primaryOnly
        overlayManager.showOverlays()
        windowTracker.start()
        observeFocusChanges()
        observeSettingsChanges()

        repositionForCurrentApp()
        applyCurrentDim(animated: false)
    }

    func disable() {
        guard isEnabled else { return }
        isEnabled = false
        appState.focusOnEnabled = false
        repositionTimer?.invalidate()
        repositionTimer = nil
        windowTracker.stop()
        cancellables.removeAll()
        overlayManager.updateAllDims(color: .black, intensity: 0, animated: true, duration: 0.3)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            // Re-enabled during the fade-out: the overlays are in use again.
            guard let self, !self.isEnabled else { return }
            self.overlayManager.removeAll()
        }
    }

    func toggle() {
        if isEnabled { disable() } else { enable() }
    }

    // MARK: - Focus Change Handling

    private func observeFocusChanges() {
        // Use WindowTracker events as a TRIGGER only.
        // Always determine the target app from NSWorkspace (more reliable than AX).
        windowTracker.focusedWindowChanged
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.repositionForCurrentApp()
            }
            .store(in: &cancellables)
    }

    /// Determine the current frontmost app and reposition overlays below it.
    private func repositionForCurrentApp() {
        guard isEnabled else { return }

        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            // No frontmost app (rare) — might be desktop
            handleDesktop()
            return
        }

        // Check if frontmost app is Finder with no windows → desktop click
        if frontApp.bundleIdentifier == "com.apple.finder" && Defaults[.focusDesktopDetection] {
            if !finderHasVisibleWindow() {
                handleDesktop()
                return
            }
        }

        // Normal case: reposition overlays below the frontmost app
        applyCurrentDim(animated: true)
        startRepositionBurst(for: frontApp.processIdentifier)
    }

    private func finderHasVisibleWindow() -> Bool {
        let options = CGWindowListOption([.optionOnScreenOnly, .excludeDesktopElements])
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        let finderPID = NSWorkspace.shared.runningApplications
            .first(where: { $0.bundleIdentifier == "com.apple.finder" })?.processIdentifier ?? 0

        return windowList.contains { info in
            let pid = info[kCGWindowOwnerPID as String] as? pid_t ?? 0
            let layer = info[kCGWindowLayer as String] as? Int ?? -1
            let bounds = info[kCGWindowBounds as String] as? [String: Any] ?? [:]
            let width = bounds["Width"] as? Double ?? 0
            return pid == finderPID && layer == 0 && width > 100
        }
    }

    private func handleDesktop() {
        repositionTimer?.invalidate()
        overlayManager.updateAllDims(
            color: .black, intensity: 0,
            animated: true, duration: Defaults[.focusAnimationSpeed]
        )
    }

    // MARK: - Burst Repositioning

    private func startRepositionBurst(for pid: pid_t) {
        repositionTimer?.invalidate()
        var tickCount = 0

        // Reposition immediately, then every 100ms for 1 second
        positionOverlaysBelow(pid: pid)

        repositionTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] timer in
            guard let self, self.isEnabled else { timer.invalidate(); return }
            tickCount += 1
            if tickCount >= 10 { timer.invalidate(); return }
            self.positionOverlaysBelow(pid: pid)
        }
    }

    private func positionOverlaysBelow(pid: pid_t) {
        let options = CGWindowListOption([.optionOnScreenOnly, .excludeDesktopElements])
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return
        }

        if let number = Self.targetWindowNumber(in: windowList, pid: pid, mode: Defaults[.focusHighlightMode]) {
            overlayManager.orderBelow(windowNumber: number)
        }
    }

    /// The window the overlays go directly beneath. `windowList` is ordered front to back.
    /// `.singleWindow` picks the app's frontmost normal window, `.allAppWindows` its backmost.
    // Note: z-order only, so another app's window sitting between two of this app's
    // windows also stays undimmed in .allAppWindows; fixing that needs per-window cutouts.
    static func targetWindowNumber(in windowList: [[String: Any]], pid: pid_t, mode: FocusHighlightMode) -> Int? {
        let appWindows = windowList.filter { info in
            info[kCGWindowOwnerPID as String] as? pid_t == pid
                && info[kCGWindowLayer as String] as? Int == 0
                && info[kCGWindowAlpha as String] as? Double != 0
        }
        let target = mode == .singleWindow ? appWindows.first : appWindows.last
        return target?[kCGWindowNumber as String] as? Int
    }

    // MARK: - Dimming

    private func applyCurrentDim(animated: Bool) {
        let color = Self.colorFromHex(Defaults[.focusColor]) ?? .black
        let intensity = CGFloat(Defaults[.focusIntensity])
        let duration = Defaults[.focusAnimationSpeed]
        overlayManager.updateAllDims(color: color, intensity: intensity, animated: animated, duration: duration)
    }

    private func observeSettingsChanges() {
        // Intensity changes: NO debounce, NO animation — must feel instant when dragging slider
        Defaults.publisher(.focusIntensity)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyCurrentDim(animated: false) }
            .store(in: &cancellables)

        // Color changes: slight debounce since user types hex
        Defaults.publisher(.focusColor)
            .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.applyCurrentDim(animated: true) }
            .store(in: &cancellables)

        Defaults.publisher(keys: .focusHighlightMode, .focusMultiMonitor, options: [])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.overlayManager.primaryScreenOnly = Defaults[.focusMultiMonitor] == .primaryOnly
                self.overlayManager.syncScreens()
                self.repositionForCurrentApp()
            }
            .store(in: &cancellables)
    }

    static func colorFromHex(_ hex: String) -> NSColor? {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard cleaned.count == 6 else { return nil }
        var rgb: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&rgb) else { return nil }
        return NSColor(
            red: CGFloat((rgb >> 16) & 0xFF) / 255.0,
            green: CGFloat((rgb >> 8) & 0xFF) / 255.0,
            blue: CGFloat(rgb & 0xFF) / 255.0,
            alpha: 1.0
        )
    }
}
