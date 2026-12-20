import AppKit
import Combine
import Defaults

/// Keeps one paper overlay per display while the overlay is in use.
@MainActor
final class PaperOverlayManager {
    private var overlays: [CGDirectDisplayID: PaperOverlayWindow] = [:]
    /// Nil while hidden.
    private var content: PaperOverlayContent?
    private var screenObserver: AnyCancellable?

    init() {
        screenObserver = NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.syncScreens() }
    }

    func show(_ content: PaperOverlayContent, duration: TimeInterval) {
        let wasHidden = self.content == nil
        self.content = content
        // Hidden overlays aren't kept in step with screen and setting changes.
        if wasHidden { syncScreens(duration: duration) }
        for overlay in overlays.values {
            overlay.apply(content, duration: duration)
            overlay.setVisible(true, duration: duration)
        }
    }

    func hide(duration: TimeInterval) {
        content = nil
        overlays.values.forEach { $0.setVisible(false, duration: duration) }
    }

    /// Add, remove and refit overlays to match the current screens and window settings.
    /// New overlays show their content at once, unless a duration is given.
    func syncScreens(duration: TimeInterval = 0) {
        guard let content else { return }
        let screens = NSScreen.screens
        let keepMenuBarClean = Defaults[.paperKeepMenuBarClean]
        let hideInScreenshots = Defaults[.paperHideInScreenshots]

        for id in Set(overlays.keys).subtracting(screens.compactMap(\.displayID)) {
            overlays.removeValue(forKey: id)?.orderOut(nil)
        }
        for screen in screens {
            guard let id = screen.displayID else { continue }
            if let overlay = overlays[id], overlay.hideInScreenshots == hideInScreenshots {
                overlay.refit(to: screen, keepMenuBarClean: keepMenuBarClean)
            } else {
                overlays[id]?.orderOut(nil)
                let overlay = PaperOverlayWindow(for: screen, keepMenuBarClean: keepMenuBarClean, hideInScreenshots: hideInScreenshots)
                overlays[id] = overlay
                overlay.apply(content, duration: duration)
                overlay.setVisible(true, duration: 0.3)
            }
        }
    }
}
