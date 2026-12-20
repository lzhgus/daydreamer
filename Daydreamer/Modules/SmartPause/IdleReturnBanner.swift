import AppKit
import SwiftUI

/// Small notice shown when the user returns from being idle, saying what happened to the
/// timer and offering the other outcome. Never takes keyboard focus; fades out on its own.
final class IdleReturnBanner {
    private static let visibleDuration: TimeInterval = 6
    private static let topMargin: CGFloat = 12

    var onFlip: (() -> Void)?
    private var panel: NSPanel?
    private var hideTimer: Timer?

    static func message(for decision: LastIdleDecision) -> String {
        switch decision.kind {
        case .countedAsBreak: return L10n.format("Counted as a natural break (%@ away)", formatAway(decision.awayDuration))
        case .resumedTimer: return L10n.string("Welcome back — timer resumed")
        }
    }

    static func flipTitle(for decision: LastIdleDecision) -> String {
        decision.kind == .countedAsBreak ? L10n.string("Undo") : L10n.string("Count as break")
    }

    static func formatAway(_ duration: TimeInterval) -> String {
        let minutes = Int(duration / 60)
        return minutes < 60 ? L10n.format("%lldm", minutes) : L10n.format("%lldh %lldm", minutes / 60, minutes % 60)
    }

    func show(_ decision: LastIdleDecision) {
        dismiss()
        let view = NSHostingView(rootView: IdleReturnBannerView(
            message: Self.message(for: decision),
            flipTitle: Self.flipTitle(for: decision),
            onFlip: { [weak self] in
                self?.dismiss()
                self?.onFlip?()
            },
            onClose: { [weak self] in self?.dismiss() }
        ))
        let size = view.fittingSize
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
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
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.contentView = view
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.midX - size.width / 2, y: area.maxY - size.height - Self.topMargin + DaydreamerTheme.bannerMargin))
        }
        panel.orderFrontRegardless()
        self.panel = panel

        let timer = Timer(timeInterval: Self.visibleDuration, repeats: false) { [weak self] _ in self?.fadeOut() }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    func dismiss() {
        hideTimer?.invalidate()
        hideTimer = nil
        panel?.close()
        panel = nil
    }

    private func fadeOut() {
        guard let fading = panel else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.4
            fading.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            // A newer banner may have replaced this one meanwhile.
            if self?.panel === fading { self?.dismiss() }
        })
    }
}

private struct IdleReturnBannerView: View {
    let message: String
    let flipTitle: String
    let onFlip: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "cup.and.saucer.fill")
                .foregroundStyle(DaydreamerTheme.accentAmber)
                .accessibilityHidden(true)
            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(DaydreamerTheme.cream)
            Button(flipTitle, action: onFlip)
                .buttonStyle(WarmButtonStyle())
            BannerCloseButton(action: onClose)
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .bannerSurface(Capsule())
    }
}
