import AppKit
import SwiftUI

/// A small countdown that follows the pointer in the last seconds before a break.
final class MouseHuggerOverlay {
    /// Seconds before the break at which the countdown appears.
    static let leadTime = 10
    private static let offset = CGSize(width: 16, height: -24)

    private(set) var panel: NSPanel?
    /// Only runs while the countdown is visible.
    private(set) var followTimer: Timer?

    /// Show the countdown, or update it if already visible.
    func show(seconds: Int) {
        let content = NSHostingView(rootView: MouseHuggerPill(text: L10n.format("%llds", seconds)))
        let size = content.fittingSize
        let panel = panel ?? Self.makePanel()
        panel.setContentSize(size)
        panel.contentView = content
        guard self.panel == nil else { return }

        self.panel = panel
        follow(smoothly: false)
        panel.orderFrontRegardless()
        let smoothly = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.follow(smoothly: smoothly) }
        RunLoop.main.add(timer, forMode: .common)
        followTimer = timer
    }

    func hide() {
        followTimer?.invalidate()
        followTimer = nil
        panel?.close()
        panel = nil
    }

    /// Where the panel's lower left corner goes: below right of the pointer, or left of it where the screen ends.
    static func targetOrigin(pointer: NSPoint, panelSize: NSSize, screenFrame: NSRect) -> NSPoint {
        var x = pointer.x + offset.width
        if x + panelSize.width > screenFrame.maxX { x = pointer.x - offset.width - panelSize.width }
        let y = pointer.y + offset.height
        return NSPoint(
            x: max(screenFrame.minX, min(x, screenFrame.maxX - panelSize.width)),
            y: max(screenFrame.minY, min(y, screenFrame.maxY - panelSize.height))
        )
    }

    private func follow(smoothly: Bool) {
        let pointer = NSEvent.mouseLocation
        guard let panel, let screen = NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? .main else { return }
        let target = Self.targetOrigin(pointer: pointer, panelSize: panel.frame.size, screenFrame: screen.frame)
        let current = panel.frame.origin
        let distance = hypot(target.x - current.x, target.y - current.y)
        guard distance > 0 else { return }
        // Window origins are whole points, so the last few are covered in one step.
        let step = smoothly && distance > 3 ? 0.4 : 1
        panel.setFrameOrigin(NSPoint(x: current.x + (target.x - current.x) * step, y: current.y + (target.y - current.y) * step))
    }

    private static func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.ignoresMouseEvents = true
        panel.sharingType = .none
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        return panel
    }
}

private struct MouseHuggerPill: View {
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(DaydreamerTheme.accentAmber).frame(width: 6, height: 6)
            Text(text)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(DaydreamerTheme.cream)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background {
            Capsule().fill(.ultraThinMaterial)
                .overlay(Capsule().fill(DaydreamerTheme.charcoal.opacity(0.74)))
                .overlay(Capsule().strokeBorder(DaydreamerTheme.edgeHighlight, lineWidth: DaydreamerTheme.hairline))
        }
        .fixedSize()
        .environment(\.colorScheme, .dark)
        .accessibilityHidden(true) // the reminder itself already has the countdown
    }
}
