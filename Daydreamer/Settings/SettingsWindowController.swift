import AppKit
import SwiftUI

final class SettingsWindowController {
    private var window: NSWindow?
    private let appState: AppState
    private let onPreviewBreak: () -> Void

    init(appState: AppState, onPreviewBreak: @escaping () -> Void) {
        self.appState = appState
        self.onPreviewBreak = onPreviewBreak
    }

    func show() {
        if let window = window {
            window.center()
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let settingsView = SettingsView(onPreviewBreak: onPreviewBreak)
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
    }
}
