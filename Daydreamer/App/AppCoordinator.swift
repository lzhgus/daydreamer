import AppKit
import Combine
import Defaults
import KeyboardShortcuts

@MainActor
final class AppCoordinator {
    let appState = AppState()
    let eventBus = EventBus()

    private(set) var timerService: MainTimerService!
    private(set) var menuBarManager: MenuBarManager!
    private(set) var breakWindowManager: BreakWindowManager!
    private(set) var settingsWindowController: SettingsWindowController!
    private(set) var preBreakNotifier: PreBreakNotifier!
    private(set) var focusController: FocusController!
    private(set) var activityManager: ActivityManager!
    private(set) var paperController: PaperController!

    private let budget = BreakBudgetManager()
    private let officeHours = OfficeHoursScheduler()
    private let plannedBreakScheduler = PlannedBreakScheduler()
    private var plannedBreaks: PlannedBreakCoordinator!
    private let focusFilter = FocusFilterCoordinator.shared
    /// The user started the timer by hand although the current Focus pauses it.
    private var isFocusFilterOverridden = false
    private let idleReturnBanner = IdleReturnBanner()
    /// Lazy so that hosting unit tests, which never calls `start()`, doesn't open the user's database.
    private lazy var stats = StatsStore.shared
    /// Screen use not yet written to `stats`.
    private var unsavedActiveSeconds: TimeInterval = 0
    private let nudgeBanner = NudgeBannerWindow()
    private let nudgeScheduler = NudgeScheduler(
        items: NudgeItem.enabledFromSettings,
        resetsAfterBreak: { Defaults[.nudgeResetAfterBreak] }
    )
    private let breakPreview = BreakPreviewController()
    private let onboarding = OnboardingWindowController()
    private var cancellables = Set<AnyCancellable>()
    private var focusWasEnabledBeforeBreak = false
    /// Skip policy of the current break, fixed when the break starts.
    private var currentSkipController = BreakSkipController(difficulty: .balanced)

    func start(onCheckForUpdates: (() -> Void)? = nil) {
        let config = currentBreakConfig()
        timerService = MainTimerService(appState: appState, eventBus: eventBus, config: config)
        plannedBreaks = PlannedBreakCoordinator(scheduler: plannedBreakScheduler, timerService: timerService, appState: appState)
        paperController = PaperController()
        menuBarManager = MenuBarManager(appState: appState, paperController: paperController, budget: budget, stats: stats)
        breakWindowManager = BreakWindowManager(appState: appState, eventBus: eventBus)
        settingsWindowController = SettingsWindowController(
            appState: appState, paperController: paperController, onCheckForUpdates: onCheckForUpdates
        ) { [weak self] in
            guard let self, !self.appState.isOnBreak else { return }
            self.breakPreview.show()
        }
        // The paper overlay would otherwise sit on top of the preview.
        breakPreview.onChange = { [weak self] isShowing in self?.paperController.isSuspended = isShowing }
        if Defaults[.breakBackgroundMode] == .scene { MetalBreakSceneRenderer.prewarm() }
        preBreakNotifier = PreBreakNotifier()
        preBreakNotifier.budget = budget
        preBreakNotifier.onStartNow = { [weak self] in self?.plannedBreaks.startNextBreak() }
        preBreakNotifier.onSnooze = { [weak self] duration in self?.snooze(by: duration) }
        preBreakNotifier.onSkip = { [weak self] in
            guard let self, Defaults[.skipDifficulty] != .hardcore, self.budget.useSkip() else { return }
            self.preBreakNotifier.dismiss()
            self.plannedBreaks.skipAwaitedBreak()
            self.timerService.skipPreBreak()
            self.budget.beginNewCycle()
            self.recordStat(.breakSkipped)
        }
        idleReturnBanner.onFlip = { [weak self] in self?.flipIdleDecision() }
        focusController = FocusController(appState: appState)
        activityManager = ActivityManager(timerService: timerService, appState: appState, eventBus: eventBus)
        nudgeScheduler.onDue = { [weak self] items in
            self?.nudgeBanner.show(items)
            self?.breakWindowManager.audioService.playNudge()
        }
        nudgeBanner.onDone = { [weak self] items in
            for _ in items { self?.recordStat(.nudgeDone) }
        }
        if Defaults[.focusOnEnabled] {
            focusController.enable()
        }
        Defaults.publisher(.focusOnEnabled)
            .sink { [weak self] change in
                guard let self else { return }
                if change.newValue && !self.focusController.isEnabled {
                    self.focusController.enable()
                } else if !change.newValue && self.focusController.isEnabled {
                    self.focusController.disable()
                }
            }
            .store(in: &cancellables)

        menuBarManager.setup(actions: QuickLookActions(
            toggleTimer: { [weak self] in self?.toggleTimer() },
            startBreak: { [weak self] in self?.startBreakNow() },
            postpone: { [weak self] in self?.snooze(by: 5 * 60) },
            openSettings: { [weak self] in self?.settingsWindowController.show() },
            quit: { NSApp.terminate(nil) },
            ignoreActivity: { [weak self] type in self?.activityManager.ignoreActivityForSession(type) },
            flipIdleDecision: { [weak self] in self?.flipIdleDecision() }
        ))

        eventBus.on(AppEvent.self)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in self?.handleEvent(event) }
            .store(in: &cancellables)

        bindCommandRouter()
        observeSettingsChanges()
        observeSleepAndLock()
        registerKeyboardShortcuts()
        paperController.start()
        officeHours.onChange = { [weak self] in self?.applyOfficeHours() }
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.everySecond() } // scheduled on the main run loop
        }
        if OnboardingPolicy.shouldShow() {
            onboarding.show { [weak self] in self?.beginSchedule() }
        } else {
            beginSchedule()
        }
    }

    /// Start counting down, once onboarding (if any) has settled the break lengths.
    private func beginSchedule() {
        timerService.updateConfig(currentBreakConfig())
        // The menu bar item already works during onboarding, so the timer may be running.
        if !appState.isRunning { startTimer() }
        officeHours.start()
        plannedBreakScheduler.start()
        focusFilter.onChange = { [weak self] _ in self?.focusFilterChanged() }
        applyFocusFilter()
        Task { await focusFilter.syncWithSystem() }
    }

    private func everySecond() {
        appState.countTimeSinceLastBreak()
        if timerService.isUserAtScreen {
            unsavedActiveSeconds += 1
            if unsavedActiveSeconds >= 60 { saveActiveTime() }
        }
        nudgeScheduler.tick(
            canShow: appState.isWorking && !timerService.isOffline && !timerService.isInPreBreakPhase
        )
    }

    func prepareToQuit() {
        guard timerService != nil else { return } // never started
        saveActiveTime()
        stats.waitForWrites()
    }

    /// Write out screen use that hasn't filled a whole minute yet.
    private func saveActiveTime() {
        guard unsavedActiveSeconds > 0 else { return }
        stats.record(.activeMinute, duration: unsavedActiveSeconds)
        unsavedActiveSeconds = 0
    }

    private func recordStat(_ kind: StatsStore.EventKind, duration: TimeInterval = 0) {
        saveActiveTime() // first, so the time counts towards the streak this event may end
        stats.record(kind, duration: duration)
    }

    private func toggleTimer() {
        // The global shortcut works during a break, so it must obey the skip policy too.
        if appState.isOnBreak && !currentSkipController.canSkip(elapsedInBreak: appState.elapsedInBreak) { return }
        if appState.isRunning {
            if appState.isOnBreak && !budget.useSkip() { return }
            officeHours.userStoppedTimer()
            timerService.skipBreak() // ends a running break so its cleanup (e.g. restoring Focus) happens
            timerService.stop()
            preBreakNotifier.dismiss()
            idleReturnBanner.dismiss()
            nudgeBanner.dismiss()
            saveActiveTime()
            breakWindowManager.audioService.stopEffect()
            breakWindowManager.closeAll()
            activityManager.stop()
            appState.timeSinceLastBreak = 0
            plannedBreaks.clearPending()
        } else {
            officeHours.userStartedTimer()
            isFocusFilterOverridden = true
            startTimer()
            applyOfficeHours()
        }
    }

    private func startTimer() {
        timerService.start()
        activityManager.start()
        budget.beginNewCycle()
        nudgeScheduler.reset()
    }

    private func snooze(by duration: TimeInterval) {
        guard appState.isWorking, budget.useSnooze() else { return }
        plannedBreaks.snoozeAwaitedBreak(by: duration)
        timerService.postpone(by: duration)
    }

    private func skipBreak() {
        guard appState.isOnBreak, budget.useSkip() else { return }
        timerService.skipBreak()
    }

    private func flipIdleDecision() {
        idleReturnBanner.dismiss()
        if timerService.flipLastIdleDecision(), appState.lastIdleDecision?.kind == .resumedTimer {
            stats.removeLatest(.naturalBreak) // counting it instead is recorded by naturalBreakTaken
        }
    }

    private func applyOfficeHours() {
        switch officeHours.status {
        case .closed:
            // A break in progress may finish; this runs again when it does.
            guard appState.isRunning, !appState.isOnBreak, !appState.isPausedForOfficeHours,
                  focusFilter.currentBehavior != .run // a Focus can keep Daydreamer running after hours
            else { return }
            suspendTimer(reason: .officeHours)
        case .open:
            guard !appState.isRunning || appState.isPausedForOfficeHours else { return }
            appState.timeSinceLastBreak = 0
            startTimer()
            applyFocusFilter()
        case .disabled:
            guard appState.isPausedForOfficeHours else { return }
            resumeTimer()
            applyFocusFilter()
        case .stoppedByUser:
            break
        }
    }

    /// Pause the timer and stop monitoring activities, until a schedule or Focus lets them run again.
    private func suspendTimer(reason: PauseReason) {
        activityManager.stop()
        preBreakNotifier.dismiss()
        idleReturnBanner.dismiss()
        nudgeBanner.dismiss()
        timerService.resume() // Smart Pause may hold the timer already; take it over
        timerService.pause(reason: reason)
    }

    private func resumeTimer() {
        timerService.resume()
        activityManager.start()
    }

    private func focusFilterChanged() {
        isFocusFilterOverridden = false
        applyFocusFilter()
        if focusFilter.currentBehavior == .noChange { applyOfficeHours() }
    }

    private func applyFocusFilter() {
        let behavior = focusFilter.currentBehavior
        if behavior == .pause && isFocusFilterOverridden { return }
        switch behavior.action(for: appState) {
        case .none:
            break
        case .pause:
            suspendTimer(reason: .focusFilter)
        case .start:
            officeHours.userStartedTimer()
            appState.timeSinceLastBreak = 0
            startTimer()
        case .resume:
            resumeTimer()
        }
    }

    private func startBreakNow() {
        if !appState.isRunning { toggleTimer() }
        plannedBreaks.startNextBreak()
    }

    private func toggleFocusOn() {
        focusController.toggle()
        // Keep the stored setting in step, since the menu and Settings display it.
        Defaults[.focusOnEnabled] = focusController.isEnabled
    }

    /// Let AppleScript and Shortcuts control the app.
    private func bindCommandRouter() {
        AppCommandRouter.shared.bind(AppCommandRouter.Backend(
            appState: appState,
            budget: budget,
            skipController: { [unowned self] in currentSkipController },
            workRemaining: { [unowned self] in timerService.workRemaining },
            todayStats: { [unowned self] in
                var today = stats.dailyStats(for: Date())
                today.activeSeconds += unsavedActiveSeconds
                return today
            },
            toggleTimer: { [unowned self] in toggleTimer() },
            startBreak: { [unowned self] in startBreakNow() },
            postpone: { [unowned self] in snooze(by: $0) },
            skipBreak: { [unowned self] in skipBreak() },
            togglePaper: { [unowned self] in paperController.togglePaper() },
            cyclePaper: { [unowned self] in paperController.cyclePreset() },
            toggleDeskLamp: { [unowned self] in paperController.toggleLamp() },
            toggleFocus: { [unowned self] in toggleFocusOn() }
        ))
    }

    private func registerKeyboardShortcuts() {
        KeyboardShortcuts.onKeyUp(for: .toggleDaydreamer) { [weak self] in self?.toggleTimer() }
        KeyboardShortcuts.onKeyUp(for: .startBreakNow) { [weak self] in self?.startBreakNow() }
        KeyboardShortcuts.onKeyUp(for: .toggleFocusOn) { [weak self] in self?.toggleFocusOn() }
        KeyboardShortcuts.onKeyUp(for: .togglePaperTexture) { [weak self] in self?.paperController.togglePaper() }
        KeyboardShortcuts.onKeyUp(for: .cyclePaperTexture) { [weak self] in self?.paperController.cyclePreset() }
        KeyboardShortcuts.onKeyUp(for: .toggleDeskLamp) { [weak self] in self?.paperController.toggleLamp() }
    }

    private func handleEvent(_ event: AppEvent) {
        switch event {
        case .breakStarted:
            breakPreview.close()
            preBreakNotifier.dismiss()
            idleReturnBanner.dismiss()
            nudgeBanner.dismiss()
            focusWasEnabledBeforeBreak = focusController.isEnabled
            if focusController.isEnabled {
                focusController.disable()
            }
            paperController.isSuspended = true
            currentSkipController = BreakSkipController(
                difficulty: Defaults[.skipDifficulty], isOutOfSkips: !budget.canSkip,
                isLongPlannedBreak: appState.isOnLongPlannedBreak
            )
            breakWindowManager.audioService.playBreakStart()
            breakWindowManager.showBreakScreen(skipController: currentSkipController) { [weak self] in
                self?.skipBreak()
            }

        case .breakEnded, .breakSkipped:
            if case .breakEnded = event {
                recordStat(.breakTaken, duration: appState.elapsedInBreak)
                nudgeScheduler.breakFinished()
            } else {
                recordStat(.breakSkipped)
            }
            breakWindowManager.audioService.playBreakEnd()
            breakWindowManager.closeAll()
            preBreakNotifier.dismiss()
            if focusWasEnabledBeforeBreak {
                focusController.enable()
            }
            paperController.isSuspended = false
            activityManager.resetIgnoredActivities()
            appState.timeSinceLastBreak = 0
            preBreakNotifier.resetDismissFlag()
            budget.beginNewCycle()
            applyOfficeHours()
            if focusFilter.currentBehavior == .pause { applyFocusFilter() }
            // Off if the break was started during a suspension that ended before the break did.
            if appState.isWorking { activityManager.start() }
            plannedBreaks.workResumed()

        case .preBreakStarted(let countdown):
            if Defaults[.showPreBreakReminder] {
                let appeared = preBreakNotifier.show(countdown: Int(countdown), timeSinceBreak: appState.timeSinceLastBreak)
                if appeared { breakWindowManager.audioService.playReminder() }
            }

        case .breakPostponed:
            preBreakNotifier.dismiss()
            recordStat(.postpone)

        case .timerTick where !timerService.isInPreBreakPhase:
            preBreakNotifier.dismiss() // the break moved further away, e.g. to wait for a planned one

        case .resumed:
            plannedBreaks.workResumed()

        case .paused(reason: .smartPause):
            nudgeBanner.dismiss() // don't let it linger into a call or video

        case .naturalBreakTaken:
            recordStat(.naturalBreak)
            nudgeScheduler.breakFinished()
            preBreakNotifier.dismiss()
            preBreakNotifier.resetDismissFlag()
            activityManager.resetIgnoredActivities()
            budget.beginNewCycle()

        case .returnedFromIdle(let decision):
            if Defaults[.idleAskOnReturn] { idleReturnBanner.show(decision) }

        default:
            break
        }
    }

    private func observeSettingsChanges() {
        Defaults.publisher(
            keys: .workDuration, .breakDuration, .longBreakEnabled, .longBreakInterval, .longBreakDuration,
            .delayWhileTyping, .idleThreshold, .idleResetThreshold,
            options: []
        )
        .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)
        .sink { [weak self] _ in
            guard let self else { return }
            self.timerService.updateConfig(self.currentBreakConfig())
        }
        .store(in: &cancellables)

        Defaults.publisher(.preBreakReminderAdvance)
            .sink { [weak self] change in self?.timerService.preBreakAdvanceSeconds = change.newValue }
            .store(in: &cancellables)

        Defaults.publisher(
            keys: .smartPauseEnabled, .smartPauseMeetings, .smartPauseVideo, .smartPauseFullscreen,
            .smartPauseGaming, .smartPauseCalendar, .smartPauseDeepFocusApps, .deepFocusAppRules,
            .dictationAppBundleIDs, .smartPauseCooldown, .idlePauseEnabled, .idleThreshold,
            .smartIdleReadingDetection,
            options: []
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in
            guard let self, self.appState.isRunning, !self.appState.isSuspended else { return }
            self.activityManager.restart()
        }
        .store(in: &cancellables)
    }

    private func observeSleepAndLock() {
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        let transitions: [(NotificationCenter, Notification.Name, OfflineReason, Bool)] = [
            (workspace, NSWorkspace.willSleepNotification, .systemSleep, true),
            (workspace, NSWorkspace.didWakeNotification, .systemSleep, false),
            (workspace, NSWorkspace.screensDidSleepNotification, .displaySleep, true),
            (workspace, NSWorkspace.screensDidWakeNotification, .displaySleep, false),
            (distributed, Notification.Name("com.apple.screenIsLocked"), .screenLock, true),
            (distributed, Notification.Name("com.apple.screenIsUnlocked"), .screenLock, false),
        ]
        // No receive(on:): willSleep must be handled before the system actually sleeps.
        // All of these are delivered on the main thread.
        for (center, name, reason, isEntering) in transitions {
            center.publisher(for: name)
                .sink { [weak self] _ in
                    if isEntering {
                        self?.timerService.enterOffline(reason)
                    } else {
                        self?.timerService.exitOffline(reason)
                    }
                }
                .store(in: &cancellables)
        }
    }

    private func currentBreakConfig() -> BreakScheduleConfig {
        BreakScheduleConfig(
            workDuration: Defaults[.workDuration],
            breakDuration: Defaults[.breakDuration],
            longBreakEnabled: Defaults[.longBreakEnabled],
            longBreakInterval: Defaults[.longBreakInterval],
            longBreakDuration: Defaults[.longBreakDuration],
            delayWhileTyping: Defaults[.delayWhileTyping],
            idleThreshold: Defaults[.idleThreshold],
            idleResetThreshold: Defaults[.idleResetThreshold]
        )
    }
}
