import AppKit

final class DimOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(for screen: NSScreen) {
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        // MUST set level to exactly kCGNormalWindowLevel (0) to match app windows.
        // Using NSWindow.Level.normal should give 0, but we force it via CGWindowLevel
        // to ensure the window server puts us at the same layer as app windows.
        // This is critical for orderWindow(.below, relativeTo:) to work across processes.
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.normalWindow)))

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        animationBehavior = .none
        // canJoinAllSpaces + stationary: overlay stays on all desktops/spaces
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]

        let dimView = NSView(frame: screen.frame)
        dimView.wantsLayer = true
        dimView.layer?.backgroundColor = NSColor.black.withAlphaComponent(0).cgColor
        contentView = dimView

        setFrame(screen.frame, display: false)
    }

    func updateDim(color: NSColor, intensity: CGFloat, animated: Bool, duration: TimeInterval = 0.3) {
        guard let layer = contentView?.layer else { return }
        let targetColor = color.withAlphaComponent(intensity).cgColor
        if animated {
            let animation = CABasicAnimation(keyPath: "backgroundColor")
            animation.fromValue = layer.backgroundColor
            animation.toValue = targetColor
            animation.duration = duration
            animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(animation, forKey: "dimAnimation")
        }
        layer.backgroundColor = targetColor
    }

    func refit(to screen: NSScreen) {
        setFrame(screen.frame, display: true)
    }
}
