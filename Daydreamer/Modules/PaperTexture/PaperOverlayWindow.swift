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
    /// The lamp being shown. Nil when off.
    private var lamp: DeskLampConfig?
    /// Counts texture reveals, so only the latest one removes the mask.
    private var revealGeneration = 0

    /// How a new texture replaces the one on screen.
    enum TextureChange: Equatable {
        case immediate
        case crossfade
        /// Uncovered from top to bottom.
        case wipe
    }

    static let wipeDuration: TimeInterval = 0.42
    static let crossfadeDuration: TimeInterval = 0.25
    static let bloomDuration: TimeInterval = 0.45
    /// Size of the light when the lamp starts to glow, as a fraction of its full radius.
    static let bloomStart: CGFloat = 0.18
    private static let easeOutCubic = CAMediaTimingFunction(controlPoints: 0.215, 0.61, 0.355, 1)

    init(for screen: NSScreen, keepMenuBarClean: Bool, hideInScreenshots: Bool) {
        self.hideInScreenshots = hideInScreenshots
        super.init(
            // Views and layers use window coordinates; refit places the window in global ones.
            contentRect: NSRect(origin: .zero, size: screen.frame.size),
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

        let view = NSView(frame: NSRect(origin: .zero, size: screen.frame.size))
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
        paperLayer.mask = nil // made for the old size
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

    func apply(
        _ content: PaperOverlayContent, duration: TimeInterval,
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    ) {
        if let tile = content.tile, tile !== tileLayer.contents as AnyObject? {
            // Nothing to replace when the paper is just being switched on.
            let isPaperVisible = tileLayer.contents != nil && paperLayer.opacity > 0
            let change = Self.textureChange(isPaperVisible: isPaperVisible, duration: duration, reduceMotion: reduceMotion)
            tileLayer.transition("contents", to: tile, duration: change == .crossfade ? Self.crossfadeDuration : 0)
            if change == .wipe { revealPaper() }
        }
        paperLayer.transition("opacity", to: content.tile == nil ? 0 : content.tileOpacity, duration: duration)
        setLamp(content.lamp, duration: duration, reduceMotion: reduceMotion)
    }

    // MARK: - Texture

    static func textureChange(isPaperVisible: Bool, duration: TimeInterval, reduceMotion: Bool) -> TextureChange {
        guard isPaperVisible, duration > 0 else { return .immediate }
        return reduceMotion ? .crossfade : .wipe
    }

    /// Whether a texture is being uncovered. The mask costs an extra compositing pass, so it must not linger.
    var isRevealingPaper: Bool { paperLayer.mask != nil }

    /// Uncover the paper from top to bottom, behind a soft edge.
    private func revealPaper() {
        revealGeneration += 1
        let generation = revealGeneration
        let size = paperLayer.bounds.size
        let feather = size.height * 0.35

        // Opaque as high as the paper, with the feathered edge below it.
        let mask = CAGradientLayer()
        mask.frame = NSRect(x: 0, y: -feather, width: size.width, height: size.height + feather)
        mask.startPoint = CGPoint(x: 0.5, y: 0)
        mask.endPoint = CGPoint(x: 0.5, y: 1)
        mask.colors = [0, 1, 1].map { CGColor(gray: 0, alpha: $0) }
        mask.locations = [0, NSNumber(value: feather / max(mask.frame.height, 1)), 1]

        let slide = CABasicAnimation(keyPath: "position.y")
        slide.fromValue = mask.position.y + mask.frame.height // just above the paper
        slide.toValue = mask.position.y
        slide.duration = Self.wipeDuration
        slide.timingFunction = CAMediaTimingFunction(name: .easeOut)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.revealGeneration == generation else { return }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            self.paperLayer.mask = nil
            CATransaction.commit()
        }
        mask.add(slide, forKey: "reveal")
        paperLayer.mask = mask
        CATransaction.commit()
    }

    // MARK: - Lamp

    /// Where the light ends, with its radius scaled by `scale`.
    static func lampEdge(_ lamp: DeskLampConfig, scale: CGFloat = 1) -> CGPoint {
        let anchor = lamp.position.anchor
        return CGPoint(x: anchor.x + lamp.radius.width * scale, y: anchor.y + lamp.radius.height * scale)
    }

    /// Switching on blooms out of the bulb and switching off gathers back into it.
    /// A lit lamp glides to its new settings. With Reduce Motion the light only fades.
    private func setLamp(_ new: DeskLampConfig?, duration: TimeInterval, reduceMotion: Bool) {
        guard new != lamp else { return } // keeps a running animation going
        let old = lamp
        lamp = new

        guard let new else {
            if let old, !reduceMotion {
                lampLayer.transition("endPoint", to: NSValue(point: Self.lampEdge(old, scale: Self.bloomStart)), duration: duration)
            }
            lampLayer.transition("opacity", to: 0, duration: duration)
            return
        }

        // Switched back on while still fading out, it glides on from there.
        let isDark = old == nil && (lampLayer.presentation() ?? lampLayer).opacity < 0.05
        let blooms = isDark && duration > 0 && !reduceMotion
        let glide = isDark || reduceMotion ? 0 : duration
        if reduceMotion && !isDark && duration > 0 {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = duration
            lampLayer.add(fade, forKey: "fade")
        }

        let (red, green, blue) = new.rgb
        let colors = DeskLampConfig.stopAlphas.map { CGColor(srgbRed: red, green: green, blue: blue, alpha: $0) }
        lampLayer.transition("startPoint", to: NSValue(point: new.position.anchor), duration: glide)
        lampLayer.transition("colors", to: colors, duration: glide)
        lampLayer.transition("locations", to: new.locations.map { NSNumber(value: $0) }, duration: glide)
        let edge = NSValue(point: Self.lampEdge(new))
        if blooms {
            let start = NSValue(point: Self.lampEdge(new, scale: Self.bloomStart))
            lampLayer.transition("endPoint", from: start, to: edge, duration: Self.bloomDuration, timing: Self.easeOutCubic)
            lampLayer.transition("opacity", to: new.intensity, duration: Self.bloomDuration, timing: Self.easeOutCubic)
        } else {
            lampLayer.transition("endPoint", to: edge, duration: glide)
            lampLayer.transition("opacity", to: new.intensity, duration: duration)
        }
    }

    // MARK: - Visibility

    private var isShown = false

    /// Fades the window. Once hidden it is ordered out, so nothing sits above secure system windows.
    func setVisible(_ visible: Bool, duration: TimeInterval) {
        guard visible != isShown else { return }
        isShown = visible
        if visible {
            orderFrontRegardless()
        } else {
            // So the lamp lights up again the next time the window is shown.
            setLamp(nil, duration: duration, reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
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
    /// Sets a property, animating from `start` or else from whatever is on screen now.
    func transition(
        _ key: String, from start: Any? = nil, to value: Any, duration: TimeInterval,
        timing: CAMediaTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    ) {
        let current = start ?? presentation()?.value(forKey: key) ?? self.value(forKey: key)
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
        animation.timingFunction = timing
        add(animation, forKey: key)
    }
}
