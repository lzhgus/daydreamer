import AppKit
import Combine
import SwiftUI

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let appState: AppState
    private let paperController: PaperController?
    private let onPreviewBreak: () -> Void
    private let onCheckForUpdates: (() -> Void)?
    private var hidingObserver: AnyCancellable?

    init(
        appState: AppState,
        paperController: PaperController? = nil,
        onCheckForUpdates: (() -> Void)? = nil,
        onPreviewBreak: @escaping () -> Void
    ) {
        self.appState = appState
        self.paperController = paperController
        self.onCheckForUpdates = onCheckForUpdates
        self.onPreviewBreak = onPreviewBreak
    }

    func show() {
        if let window = window {
            window.center()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let settingsView = SettingsView(
            onPreviewBreak: onPreviewBreak, onCheckForUpdates: onCheckForUpdates, paperController: paperController
        )
        let hostingController = NSHostingController(rootView: settingsView.followsAppLanguage())
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 680, height: 480),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hostingController
        window.titlebarAppearsTransparent = true
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
        // The views stay alive in a closed, minimized, hidden or inactive window, and may not hear that the pointer left.
        hidingObserver = NotificationCenter.default.publisher(for: NSWindow.willCloseNotification, object: window)
            .merge(with: NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification, object: window)
                .filter { ($0.object as? NSWindow)?.occlusionState.contains(.visible) == false })
            .merge(with: NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification, object: window))
            .sink { [weak self] _ in self?.paperController?.setPreview(nil) }
    }
}
