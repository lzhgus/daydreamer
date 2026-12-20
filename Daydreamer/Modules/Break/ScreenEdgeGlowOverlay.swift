import AppKit

/// A soft amber glow along the edges of every screen in the last seconds before a break.
/// Core Animation does the breathing, and the windows only exist while the glow is visible.
final class ScreenEdgeGlowOverlay {
    /// Seconds before the break at which the glow appears.
    static let leadTime = 15

    private(set) var windows: [NSWindow] = []

    /// Does nothing while already visible.
    func show(
        on screenFrames: [NSRect] = NSScreen.screens.map(\.frame),
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    ) {
        guard windows.isEmpty else { return }
        windows = screenFrames.map { Self.makeWindow(screenFrame: $0, isBreathing: !reduceMotion) }
        windows.forEach { $0.orderFrontRegardless() }
        Self.fade(windows, to: 1, duration: reduceMotion ? 2.5 : 1.2)
    }

    func hide() {
        guard !windows.isEmpty else { return }
        let closing = windows
        windows = []
        Self.fade(closing, to: 0, duration: 0.3) {
            for window in closing {
                window.contentView = nil // also ends the breathing animation
                window.orderOut(nil)
            }
        }
    }

    static func makeWindow(screenFrame: NSRect, isBreathing: Bool) -> NSWindow {
        // Views and layers use window coordinates; only the window itself is placed in global ones.
        let bounds = NSRect(origin: .zero, size: screenFrame.size)
        let panel = NSPanel(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar // so the top edge isn't hidden by the menu bar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        panel.sharingType = .none
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.alphaValue = 0 // faded in by show
        panel.setFrame(screenFrame, display: false)

        let view = NSView(frame: bounds)
        view.wantsLayer = true
        let glow = CALayer()
        glow.frame = bounds
        edgeLayers(in: bounds).forEach(glow.addSublayer)
        if isBreathing { glow.add(breathing(), forKey: "breathing") }
        view.layer?.addSublayer(glow)
        panel.contentView = view
        return panel
    }

    /// One gradient per edge, strongest at the edge. The center stays clear.
    private static func edgeLayers(in bounds: NSRect) -> [CAGradientLayer] {
        let depth = (min(bounds.width, bounds.height) * 0.09).rounded()
        let amber = NSColor(DaydreamerTheme.accentAmber)
        let strips: [(frame: NSRect, start: CGPoint, end: CGPoint)] = [
            (NSRect(x: 0, y: 0, width: depth, height: bounds.height), CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5)),
            (NSRect(x: bounds.width - depth, y: 0, width: depth, height: bounds.height), CGPoint(x: 1, y: 0.5), CGPoint(x: 0, y: 0.5)),
            (NSRect(x: 0, y: 0, width: bounds.width, height: depth), CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1)),
            (NSRect(x: 0, y: bounds.height - depth, width: bounds.width, height: depth), CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0)),
        ]
        return strips.map { strip in
            let layer = CAGradientLayer()
            layer.frame = strip.frame
            layer.startPoint = strip.start
            layer.endPoint = strip.end
            layer.colors = [0.4, 0.13, 0].map { amber.withAlphaComponent($0).cgColor }
            layer.locations = [0, 0.45, 1]
            return layer
        }
    }

    private static func breathing() -> CAAnimation {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = 1
        animation.toValue = 0.45
        animation.duration = 2.5
        animation.autoreverses = true
        animation.repeatCount = .infinity
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        return animation
    }

    private static func fade(_ windows: [NSWindow], to alpha: CGFloat, duration: TimeInterval, completion: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            windows.forEach { $0.animator().alphaValue = alpha }
        }, completionHandler: completion)
    }
}
