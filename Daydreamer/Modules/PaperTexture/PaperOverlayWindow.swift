import AppKit

/// What every paper overlay currently displays.
struct PaperOverlayContent {
    /// Nil when only the lamp is on.
    var tile: CGImage?
    var tileOpacity: Double
    /// Nil when the lamp is off.
    var lamp: DeskLampConfig?
}

/// Click-through panel showing the paper texture and desk lamp on one screen.
/// Everything is static Core Animation content, so it costs no CPU while unchanged.
final class PaperOverlayWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Fixed for the window's lifetime. Inside the app, AppKit ignores `.none` after `sharingType` has been
    /// changed back once, so switching this setting needs a new window.
    let hideInScreenshots: Bool

    private let paperLayer = CAReplicatorLayer() // rows of `rowLayer`
    private let rowLayer = CAReplicatorLayer() // columns of `tileLayer`
    private let tileLayer = CALayer()
    private let lampLayer = CAGradientLayer()

    init(for screen: NSScreen, keepMenuBarClean: Bool, hideInScreenshots: Bool) {
        self.hideInScreenshots = hideInScreenshots
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        sharingType = hideInScreenshots ? .none : .readOnly
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        ignoresMouseEvents = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        alphaValue = 0 // faded in by setVisible

        let view = NSView()
        view.wantsLayer = true
        contentView = view
        rowLayer.addSublayer(tileLayer)
        paperLayer.addSublayer(rowLayer)
        paperLayer.opacity = 0
        lampLayer.type = .radial
        lampLayer.opacity = 0
        view.layer?.addSublayer(paperLayer)
        view.layer?.addSublayer(lampLayer)

        refit(to: screen, keepMenuBarClean: keepMenuBarClean)
    }

    /// The part of a screen to cover. Menu bar height differs per screen (notch, external displays).
    static func coveredFrame(screenFrame: NSRect, visibleFrame: NSRect, safeAreaTop: CGFloat, keepMenuBarClean: Bool) -> NSRect {
        guard keepMenuBarClean else { return screenFrame }
        var frame = screenFrame
        frame.size.height -= max(safeAreaTop, screenFrame.maxY - visibleFrame.maxY)
        return frame
    }

    func refit(to screen: NSScreen, keepMenuBarClean: Bool) {
        setFrame(Self.coveredFrame(
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            safeAreaTop: screen.safeAreaInsets.top,
            keepMenuBarClean: keepMenuBarClean
        ), display: false)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let bounds = NSRect(origin: .zero, size: frame.size)
        // One tile pixel per display pixel keeps the grain crisp on Retina and standard screens.
        let side = CGFloat(PaperTextureGenerator.tileSize) / screen.backingScaleFactor
        tileLayer.frame = NSRect(x: 0, y: 0, width: side, height: side)
        tileLayer.contentsScale = screen.backingScaleFactor
        rowLayer.frame = bounds
        rowLayer.instanceCount = Int(ceil(bounds.width / side))
        rowLayer.instanceTransform = CATransform3DMakeTranslation(side, 0, 0)
        paperLayer.frame = bounds
        paperLayer.instanceCount = Int(ceil(bounds.height / side))
        paperLayer.instanceTransform = CATransform3DMakeTranslation(0, side, 0)
        lampLayer.frame = bounds
        lampLayer.contentsScale = screen.backingScaleFactor
        CATransaction.commit()
    }

    func apply(_ content: PaperOverlayContent, duration: TimeInterval) {
        if let tile = content.tile, tile !== tileLayer.contents as AnyObject? {
            // Nothing to crossfade from when the paper is just being switched on.
            tileLayer.transition("contents", to: tile, duration: tileLayer.contents == nil ? 0 : duration)
        }
        paperLayer.transition("opacity", to: content.tile == nil ? 0 : content.tileOpacity, duration: duration)

        if let lamp = content.lamp {
            let anchor = lamp.position.anchor
            let edge = CGPoint(x: anchor.x + lamp.radius.width, y: anchor.y + lamp.radius.height)
            let (red, green, blue) = lamp.rgb
            let colors = DeskLampConfig.stopAlphas.map { CGColor(srgbRed: red, green: green, blue: blue, alpha: $0) }
            lampLayer.transition("startPoint", to: NSValue(point: anchor), duration: duration)
            lampLayer.transition("endPoint", to: NSValue(point: edge), duration: duration)
            lampLayer.transition("colors", to: colors, duration: duration)
            lampLayer.transition("locations", to: lamp.locations.map { NSNumber(value: $0) }, duration: duration)
        }
        lampLayer.transition("opacity", to: content.lamp?.intensity ?? 0, duration: duration)
    }

    private var isShown = false

    /// Fades the window. Once hidden it is ordered out, so nothing sits above secure system windows.
    func setVisible(_ visible: Bool, duration: TimeInterval) {
        guard visible != isShown else { return }
        isShown = visible
        if visible { orderFrontRegardless() }
        guard duration > 0 else {
            alphaValue = visible ? 1 : 0
            if !visible { orderOut(nil) }
            return
        }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            animator().alphaValue = visible ? 1 : 0
        }, completionHandler: { [weak self] in
            // Shown again during the fade-out: keep it on screen.
            guard let self, !self.isShown else { return }
            self.orderOut(nil)
        })
    }
}

private extension CALayer {
    /// Sets a property, animating from whatever is on screen now.
    func transition(_ key: String, to value: Any, duration: TimeInterval) {
        let current = presentation()?.value(forKey: key) ?? self.value(forKey: key)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        setValue(value, forKey: key)
        CATransaction.commit()
        removeAnimation(forKey: key)
        guard duration > 0 else { return }
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = current
        animation.toValue = value
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        add(animation, forKey: key)
    }
}
