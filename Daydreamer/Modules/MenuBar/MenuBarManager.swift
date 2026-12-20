import AppKit
import Combine
import Defaults
import SwiftUI

/// The menu bar item. A click opens the Quick Look panel; a right-click opens a short menu.
@MainActor
final class MenuBarManager: NSObject, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private let appState: AppState
    private let paperController: PaperController
    private let budget: BreakBudgetManager
    private let stats: StatsStore
    private var actions: QuickLookActions!
    private var popover: NSPopover?
    private var outsideClickMonitor: Any?
    /// When the panel last closed, in event time.
    private var popoverClosedAt: TimeInterval = 0
    private var cancellables = Set<AnyCancellable>()

    init(appState: AppState, paperController: PaperController, budget: BreakBudgetManager, stats: StatsStore) {
        self.appState = appState
        self.paperController = paperController
        self.budget = budget
        self.stats = stats
        super.init()
    }

    func setup(actions: QuickLookActions) {
        self.actions = actions
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = Self.menuBarIcon()
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(statusItemClicked)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        observeState()
    }

    private static func menuBarIcon() -> NSImage {
        let icon = NSImage(named: "MenuBarIcon") ?? NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: "Daydreamer")!
        icon.isTemplate = true
        icon.size = NSSize(width: 20, height: 20)
        return icon
    }

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            closePopover()
            showMenu()
        } else if popover != nil {
            closePopover()
        } else if ProcessInfo.processInfo.systemUptime - popoverClosedAt > 0.3 {
            // Otherwise this very click already closed the panel by landing outside it.
            showPopover()
        }
    }

    // MARK: - Quick Look panel

    private func showPopover() {
        guard let button = statusItem.button else { return }
        var panelActions = actions!
        panelActions.startBreak = { [weak self] in
            self?.closePopover()
            self?.actions.startBreak()
        }
        panelActions.openSettings = { [weak self] in
            self?.closePopover()
            self?.actions.openSettings()
        }
        let controller = NSHostingController(rootView: QuickLookPopoverView(
            appState: appState, paperController: paperController, budget: budget, stats: stats, actions: panelActions
        ).followsAppLanguage())
        controller.sizingOptions = .preferredContentSize
        let popover = NSPopover()
        popover.behavior = .transient
        popover.delegate = self
        popover.contentViewController = controller
        self.popover = popover
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        // Key, so Esc and shortcuts work, but without activating Daydreamer over the user's app.
        controller.view.window?.makeKey()
        // .transient alone misses clicks in other apps while Daydreamer isn't active.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePopover() } // delivered on the main thread
        }
    }

    private func closePopover() { popover?.performClose(nil) }

    /// Drops the whole view tree, so nothing keeps refreshing while the panel is closed.
    func popoverDidClose(_ notification: Notification) {
        outsideClickMonitor.map(NSEvent.removeMonitor)
        outsideClickMonitor = nil
        paperController.setPreview(nil)
        popover?.contentViewController = nil
        popover = nil
        popoverClosedAt = ProcessInfo.processInfo.systemUptime
    }

    // MARK: - Right-click menu

    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: L10n.string("Start Break Now"), action: #selector(startBreakAction), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.string("Settings..."), action: #selector(openSettingsAction), keyEquivalent: ",").target = self
        menu.addItem(withTitle: L10n.string("Quit"), action: #selector(quitAction), keyEquivalent: "q").target = self
        // Attached only while open: a status item with a menu never sends its click action.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func startBreakAction() { actions.startBreak() }
    @objc private func openSettingsAction() { actions.openSettings() }
    @objc private func quitAction() { actions.quit() }

    // MARK: - State Observation

    private func observeState() {
        appState.$timerState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in self?.updateDisplay(state: state) }
            .store(in: &cancellables)

        // Update menu bar button when activity changes
        appState.$currentActivity
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.updateActivityDisplay() }
            .store(in: &cancellables)

        Defaults.publisher(.appLanguage, options: [])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] change in
                L10n.syncSystemLanguagePreference(change.newValue)
                self?.updateActivityDisplay()
            }
            .store(in: &cancellables)
    }

    private func updateActivityDisplay() {
        guard let button = statusItem.button else { return }
        if let activity = appState.currentActivity {
            button.title = " " + activity.type.displayName
            button.image = NSImage(systemSymbolName: activityIcon(activity.type), accessibilityDescription: activity.type.displayName)
        } else {
            button.image = Self.menuBarIcon()
            updateDisplay(state: appState.timerState)
        }
    }

    private func activityIcon(_ type: ActivityType) -> String {
        switch type {
        case .meeting: return "phone.fill"
        case .videoPlayback: return "play.rectangle.fill"
        case .calendarEvent: return "calendar"
        case .gaming: return "gamecontroller.fill"
        case .deepFocusApp: return "scope"
        case .fullscreen: return "arrow.up.left.and.arrow.down.right"
        case .idle: return "moon.fill"
        case .screenLock: return "lock.fill"
        }
    }

    private func updateDisplay(state: TimerState) {
        guard let button = statusItem.button else { return }
        let isPausedByFocus = appState.isPausedForFocusFilter
        button.toolTip = isPausedByFocus ? L10n.string("Paused by Focus") : nil

        // Respect "Icon only" display option
        guard Defaults[.menuBarDisplayOption] == .iconAndText else {
            button.title = ""
            return
        }

        let style = Defaults[.timerDisplayStyle]
        switch state {
        case .stopped:
            button.title = ""
        case .working(let remaining):
            button.title = " " + MenuBarTimerDisplay.format(remaining: remaining, style: style)
        case .preBreak(let countdown):
            button.title = " ⚡ " + L10n.format("%llds", Int(countdown))
        case .onBreak(let remaining):
            button.title = " 💤 " + L10n.format("%llds", Int(remaining))
        case .paused:
            button.title = isPausedByFocus ? " ⏸ " + L10n.string("Paused by Focus") : " ⏸"
        }
    }
}
