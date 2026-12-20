import AppKit
import SwiftUI
import Defaults

/// Shows nudges near the top of the screen without ever taking keyboard focus.
@MainActor
final class NudgeBannerWindow {
    private static let visibleDuration: TimeInterval = 6
    /// Leaves room above for `IdleReturnBanner`, so the two never overlap.
    private static let topMargin: CGFloat = 64

    /// The user clicked Done on these.
    var onDone: (([NudgeItem]) -> Void)?
    private(set) var panel: NSPanel?
    private var items: [NudgeItem] = []
    private var hideTimer: Timer?

    /// Adds to the banner already on screen, if any, so nudges never stack up.
    func show(_ newItems: [NudgeItem]) {
        let isUpdate = panel != nil
        let merged = items + newItems.filter { new in !items.contains { $0.id == new.id } }
        dismiss()
        items = merged

        let view = NSHostingView(rootView: NudgeBannerView(
            items: merged,
            animatesIn: !isUpdate,
            onDone: { [weak self] in
                self?.dismiss()
                self?.onDone?(merged)
            },
            onClose: { [weak self] in self?.dismiss() }
        ))
        let panel = Self.makePanel(content: view)
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.midX - panel.frame.width / 2, y: area.maxY - panel.frame.height - Self.topMargin + DaydreamerTheme.bannerMargin))
        }
        self.panel = panel
        panel.orderFrontRegardless()

        guard !Defaults[.nudgeHoldUntilDismissed] else { return }
        let timer = Timer(timeInterval: Self.visibleDuration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.fadeOut() } // scheduled on the main run loop
        }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    func dismiss() {
        hideTimer?.invalidate()
        hideTimer = nil
        panel?.close()
        panel = nil
        items = []
    }

    private static func makePanel(content: NSView) -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: content.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false // drawn by bannerSurface
        panel.sharingType = .none
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.contentView = content
        return panel
    }

    private func fadeOut() {
        guard let fading = panel else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.4
            fading.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { // AppKit calls back on the main thread
                // A newer banner may have replaced this one meanwhile.
                if self?.panel === fading { self?.dismiss() }
            }
        })
    }
}
