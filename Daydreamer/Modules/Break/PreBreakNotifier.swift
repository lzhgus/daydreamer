// Daydreamer/Modules/Break/PreBreakNotifier.swift
import AppKit
import SwiftUI
import Defaults

final class PreBreakNotifier {
    private var window: NSPanel?
    var onStartNow: (() -> Void)?
    var onSnooze: ((TimeInterval) -> Void)?
    var onSkip: (() -> Void)?
    /// Limits shown on, and enforced by, the snooze and skip buttons.
    var budget: BreakBudgetManager?
    private let viewModel = PreBreakViewModel()
    /// When the user clicks X, suppress re-showing until next work cycle.
    private var dismissedByUser = false

    /// Show the reminder, or update its countdown if already visible.
    /// Returns true only when it newly appeared, so callers can play a sound once.
    @discardableResult
    func show(countdown: Int, timeSinceBreak: TimeInterval = 0) -> Bool {
        if dismissedByUser { return false }

        viewModel.countdown = countdown
        viewModel.timeSinceBreak = Int(timeSinceBreak / 60)
        viewModel.canSnooze = budget?.canSnooze ?? true
        viewModel.canSkip = (budget?.canSkip ?? true) && Defaults[.skipDifficulty] != .hardcore
        viewModel.budgetSummary = budget?.summary

        // No need to recreate the view — the ViewModel updates drive SwiftUI
        guard window == nil else { return false }
        viewModel.total = max(countdown, 1)
        createWindow()
        installView()
        return true
    }

    func dismiss() {
        window?.close()
        window = nil
    }

    func dismissByUser() {
        dismissedByUser = true
        dismiss()
    }

    func resetDismissFlag() {
        dismissedByUser = false
    }

    private func createWindow() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 220),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary]
        panel.ignoresMouseEvents = false

        if let screen = NSScreen.main {
            let x = screen.frame.midX - 210
            let y = screen.frame.maxY - 280
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }
        panel.orderFront(nil)
        self.window = panel
    }

    /// Create the SwiftUI view ONCE and install it. Subsequent updates go through viewModel.
    private func installView() {
        let view = PreBreakNotifierView(
            model: viewModel,
            onStartNow: { [weak self] in
                self?.dismiss()
                self?.onStartNow?()
            },
            onSnooze: { [weak self] (duration: TimeInterval) in
                self?.dismiss()
                self?.onSnooze?(duration)
            },
            onSkip: { [weak self] in
                self?.dismiss()
                self?.onSkip?()
            },
            onDismiss: { [weak self] in
                self?.dismissByUser()
            }
        )
        let hostingView = NSHostingView(rootView: view.followsAppLanguage())
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = .clear
        window?.contentView = hostingView
    }
}
