import AppKit
import Combine

final class DimOverlayManager {
    private var overlays: [CGDirectDisplayID: DimOverlayWindow] = [:]
    private var screenObserver: Any?
    /// When true, only the primary (menu bar) screen is dimmed.
    var primaryScreenOnly = false

    private var targetScreens: [NSScreen] {
        // NSScreen.main is the screen with keyboard focus; the primary one is always first.
        primaryScreenOnly ? Array(NSScreen.screens.prefix(1)) : NSScreen.screens
    }

    func showOverlays() {
        removeAll()
        for screen in targetScreens {
            guard let displayID = screen.displayID else { continue }
            let overlay = DimOverlayWindow(for: screen)
            overlay.orderFront(nil)
            overlays[displayID] = overlay
        }
        observeScreenChanges()
    }

    func removeAll() {
        stopObservingScreenChanges()
        for (_, overlay) in overlays {
            overlay.contentView?.layer?.removeAllAnimations()
            overlay.orderOut(nil)
        }
        overlays.removeAll()
    }

    func updateAllDims(color: NSColor, intensity: CGFloat, animated: Bool, duration: TimeInterval) {
        for (_, overlay) in overlays {
            overlay.updateDim(color: color, intensity: intensity, animated: animated, duration: duration)
        }
    }

    func setLevel(_ level: NSWindow.Level) {
        for (_, overlay) in overlays {
            overlay.level = level
        }
    }

    /// Order all overlays just BELOW the given window number.
    /// This positions overlays between the focused window (above) and everything else (below).
    /// `orderWindow(.below, relativeTo:)` works across apps — the window number
    /// can belong to any application.
    func orderBelow(windowNumber: Int) {
        for (_, overlay) in overlays {
            overlay.order(.below, relativeTo: windowNumber)
        }
    }

    /// Order all overlays to front (fallback).
    func orderFront() {
        for (_, overlay) in overlays {
            overlay.orderFront(nil)
        }
    }

    /// Get window numbers of all overlays (for diagnostics).
    func windowNumbers() -> [Int] {
        overlays.values.map { $0.windowNumber }
    }

    private func observeScreenChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in self?.syncScreens() }
    }

    private func stopObservingScreenChanges() {
        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }
    }

    /// Add, remove and refit overlays to match the current target screens.
    func syncScreens() {
        let currentScreenIDs = Set(targetScreens.compactMap(\.displayID))
        let existingIDs = Set(overlays.keys)
        for id in existingIDs.subtracting(currentScreenIDs) {
            overlays[id]?.orderOut(nil)
            overlays.removeValue(forKey: id)
        }
        for screen in targetScreens {
            guard let id = screen.displayID else { continue }
            if overlays[id] == nil {
                let overlay = DimOverlayWindow(for: screen)
                overlay.orderFront(nil)
                overlays[id] = overlay
            } else {
                overlays[id]?.refit(to: screen)
            }
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        guard let num = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        return CGDirectDisplayID(num.uint32Value)
    }
}
