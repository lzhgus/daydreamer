import AppKit

/// Shows the break screen for a few seconds from Settings. It runs on an `AppState` and windows of its
/// own, so the work timer, break count and stats never hear about it.
@MainActor
final class BreakPreviewController {
    static let duration: TimeInterval = 5

    /// Called with true when a preview starts and false when it ends.
    var onChange: ((Bool) -> Void)?
    let appState = AppState()
    private(set) var isActive = false
    private lazy var windowManager = BreakWindowManager(appState: appState, eventBus: EventBus())
    private var timer: Timer?

    func show() {
        guard !isActive else { return }
        begin()
        windowManager.showBreakScreen(skipController: BreakSkipController(difficulty: .casual), isPreview: true) { [weak self] in
            MainActor.assumeIsolated { self?.close() } // from a button or key press
        }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() } // scheduled on the main run loop
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Starts the countdown without showing anything.
    func begin() {
        isActive = true
        appState.elapsedInBreak = 0
        appState.timerState = .onBreak(remaining: Self.duration)
        onChange?(true)
    }

    func tick() {
        guard isActive else { return }
        appState.elapsedInBreak += 1
        let remaining = Self.duration - appState.elapsedInBreak
        appState.timerState = .onBreak(remaining: max(0, remaining))
        if remaining <= 0 { close() }
    }

    func close() {
        guard isActive else { return }
        isActive = false
        if let timer { // nil if nothing was shown
            timer.invalidate()
            self.timer = nil
            windowManager.closeAll()
        }
        onChange?(false)
    }
}
