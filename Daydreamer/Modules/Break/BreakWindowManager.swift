// Daydreamer/Modules/Break/BreakWindowManager.swift
import AppKit
import SwiftUI
import Defaults

private class BreakWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class BreakWindowManager {
    private var windows: [NSWindow] = []
    private var sceneViews: [MetalBreakSceneView] = []
    private let appState: AppState
    private let eventBus: EventBus
    let audioService = BreakAudioService()
    private var escPressCount = 0
    private var escResetTimer: Timer?
    private var localMonitor: Any?

    init(appState: AppState, eventBus: EventBus) {
        self.appState = appState
        self.eventBus = eventBus
    }

    /// A preview shows a close button instead of the usual ones, and a single Esc calls `onSkip`.
    func showBreakScreen(skipController: BreakSkipController, isPreview: Bool = false, onSkip: @escaping () -> Void) {
        escPressCount = 0
        closeAll()

        let bgMode = Defaults[.breakBackgroundMode]

        // Determine scene (only for .scene mode)
        let scene: BreakScene? = (bgMode == .scene)
            ? BuiltInScenes.find(id: Defaults[.selectedScene])
            : nil

        // Start music (works for all modes)
        audioService.startAmbientAudio(fileName: scene?.ambientAudioFile)

        for screen in NSScreen.screens {
            windows.append(createBreakWindow(
                screenFrame: screen.frame,
                scene: scene,
                backgroundImage: Self.backgroundImage(for: bgMode, screen: screen),
                skipController: skipController,
                isPreview: isPreview,
                onSkip: onSkip
            ))
        }

        if let firstWindow = windows.first {
            firstWindow.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        for window in windows.dropFirst() {
            window.orderFront(nil)
        }
        Self.fade(windows, to: 1, duration: 0.45, timing: .easeOut)

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 {
                if isPreview {
                    onSkip()
                    return nil
                }
                self.handleEscPress(skipController: skipController, onSkip: onSkip)
                return nil
            }
            return event
        }
    }

    func closeAll() {
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
        escResetTimer?.invalidate()
        escResetTimer = nil
        audioService.stopAmbientAudio()

        let closingWindows = windows
        let closingScenes = sceneViews
        windows.removeAll()
        sceneViews.removeAll()
        guard !closingWindows.isEmpty else { return }
        closingWindows.forEach { $0.ignoresMouseEvents = true }
        Self.fade(closingWindows, to: 0, duration: 0.28, timing: .easeInEaseOut) {
            closingScenes.forEach { $0.cleanup() }
            for window in closingWindows {
                window.contentView = nil
                window.orderOut(nil)
            }
        }
    }

    private static func fade(
        _ windows: [NSWindow], to alpha: CGFloat, duration: TimeInterval,
        timing: CAMediaTimingFunctionName, completion: (() -> Void)? = nil
    ) {
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: timing)
            windows.forEach { $0.animator().alphaValue = alpha }
        }, completionHandler: completion)
    }

    /// Builds the window covering one screen. With neither a scene nor an image, the overlay draws its own gradient.
    func createBreakWindow(
        screenFrame: NSRect,
        scene: BreakScene?,
        backgroundImage: NSImage?,
        skipController: BreakSkipController,
        isPreview: Bool = false,
        onSkip: @escaping () -> Void
    ) -> NSWindow {
        // Views and layers use window coordinates; only the window itself is placed in global ones.
        let bounds = NSRect(origin: .zero, size: screenFrame.size)
        let window = BreakWindow(contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.setFrame(screenFrame, display: false)
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        window.isOpaque = true
        window.backgroundColor = .black
        window.hasShadow = false
        window.animationBehavior = .none
        window.alphaValue = 0 // faded in by showBreakScreen

        let container: NSView
        if let scene {
            let sceneView = MetalBreakSceneView(frame: bounds)
            sceneView.configure(with: scene, renderer: MetalBreakSceneRenderer(scene: scene))
            sceneViews.append(sceneView)
            container = sceneView
        } else {
            container = NSView(frame: bounds)
            container.wantsLayer = true
            if let backgroundImage {
                addImageLayers(backgroundImage, to: container)
            }
        }
        window.contentView = container

        let hostingView = NSHostingView(rootView: BreakOverlayView(
            appState: appState, scene: scene, hasExternalBackground: backgroundImage != nil,
            onSkip: onSkip, onLockScreen: { Self.lockScreen() },
            skipController: skipController, isPreview: isPreview
        ))
        hostingView.frame = bounds
        hostingView.autoresizingMask = [.width, .height]
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = .clear
        container.addSubview(hostingView)
        return window
    }

    // MARK: - Background Images

    /// Nil for scenes, and when the image can't be read (missing file, another app's protected container).
    private static func backgroundImage(for mode: BreakBackgroundMode, screen: NSScreen) -> NSImage? {
        switch mode {
        case .scene:
            return nil
        case .wallpaper:
            return NSWorkspace.shared.desktopImageURL(for: screen)
                .flatMap { NSImage(contentsOf: $0) }
                .flatMap { applyGaussianBlur(to: $0, radius: 40) }
        case .customImage:
            return Defaults[.customBackgroundImagePath].flatMap { NSImage(contentsOfFile: $0) }
        }
    }

    private func addImageLayers(_ image: NSImage, to container: NSView) {
        let imageLayer = CALayer()
        imageLayer.frame = container.bounds
        imageLayer.contents = image
        imageLayer.contentsGravity = .resizeAspectFill
        container.layer?.addSublayer(imageLayer)

        // Subtle darken for text readability
        let tintLayer = CALayer()
        tintLayer.frame = container.bounds
        tintLayer.backgroundColor = NSColor.black.withAlphaComponent(0.3).cgColor
        container.layer?.addSublayer(tintLayer)
    }

    static func applyGaussianBlur(to image: NSImage, radius: Double) -> NSImage? {
        guard let tiffData = image.tiffRepresentation,
              let ciImage = CIImage(data: tiffData) else { return nil }

        // Repeat the edge pixels outwards, or the blur mixes in transparency and darkens the borders.
        let blurred = ciImage.clampedToExtent()
            .applyingGaussianBlur(sigma: radius)
            .cropped(to: ciImage.extent)
        let rep = NSCIImageRep(ciImage: blurred)
        let result = NSImage(size: rep.size)
        result.addRepresentation(rep)
        return result
    }

    // MARK: - Esc to Skip

    func handleEscPress(skipController: BreakSkipController, onSkip: () -> Void) {
        guard skipController.canSkip(elapsedInBreak: appState.elapsedInBreak) else {
            escPressCount = 0
            return
        }
        escPressCount += 1
        escResetTimer?.invalidate()
        if escPressCount >= 2 {
            escPressCount = 0
            onSkip()
        } else {
            escResetTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
                self?.escPressCount = 0
            }
        }
    }

    static func lockScreen() {
        let task = Process()
        task.launchPath = "/usr/bin/pmset"
        task.arguments = ["displaysleepnow"]
        try? task.run()
    }
}
