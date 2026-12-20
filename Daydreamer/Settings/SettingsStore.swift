import Foundation
import Defaults
import KeyboardShortcuts

extension Defaults.Keys {
    static let hasCompletedOnboarding = Key<Bool>("hasCompletedOnboarding", default: false)

    static let launchAtLogin = Key<Bool>("launchAtLogin", default: false)
    static let menuBarDisplayOption = Key<MenuBarDisplayOption>("menuBarDisplayOption", default: .iconOnly)
    static let timerDisplayStyle = Key<TimerDisplayStyle>("timerDisplayStyle", default: .shortMinutes)

    static let workDuration = Key<TimeInterval>("workDuration", default: 20 * 60)
    static let breakDuration = Key<TimeInterval>("breakDuration", default: 20)
    static let longBreakEnabled = Key<Bool>("longBreakEnabled", default: true)
    static let longBreakInterval = Key<Int>("longBreakInterval", default: 4)
    static let longBreakDuration = Key<TimeInterval>("longBreakDuration", default: 3 * 60)
    static let delayWhileTyping = Key<Bool>("delayWhileTyping", default: true)
    static let skipDifficulty = Key<SkipDifficulty>("skipDifficulty", default: .balanced)

    // Break budget (0 = no limit)
    static let maxSnoozesPerBreak = Key<Int>("maxSnoozesPerBreak", default: 0)
    static let dailySnoozeLimit = Key<Int>("dailySnoozeLimit", default: 0)
    static let dailySkipLimit = Key<Int>("dailySkipLimit", default: 0)

    // Office hours. Weekdays use Calendar numbering (1 = Sunday).
    static let officeHoursEnabled = Key<Bool>("officeHoursEnabled", default: false)
    static let officeHoursStartHour = Key<Int>("officeHoursStartHour", default: 9)
    static let officeHoursEndHour = Key<Int>("officeHoursEndHour", default: 18)
    static let officeHoursWeekdays = Key<[Int]>("officeHoursWeekdays", default: [2, 3, 4, 5, 6])

    static let plannedBreaks = Key<[PlannedBreak]>("plannedBreaks", default: [])

    static let showPreBreakReminder = Key<Bool>("showPreBreakReminder", default: true)
    static let preBreakReminderAdvance = Key<TimeInterval>("preBreakReminderAdvance", default: 60)
    static let preBreakReminderDuration = Key<TimeInterval>("preBreakReminderDuration", default: 10)
    static let playReminderSound = Key<Bool>("playReminderSound", default: true)
    static let preBreakEdgeGlowEnabled = Key<Bool>("preBreakEdgeGlowEnabled", default: true)
    static let preBreakMouseHuggerEnabled = Key<Bool>("preBreakMouseHuggerEnabled", default: false)

    static let focusOnEnabled = Key<Bool>("focusOnEnabled", default: false)
    static let focusIntensity = Key<Double>("focusIntensity", default: 0.6)
    static let focusColor = Key<String>("focusColor", default: "000000")
    static let focusAnimationSpeed = Key<Double>("focusAnimationSpeed", default: 0.3)
    static let focusHighlightMode = Key<FocusHighlightMode>("focusHighlightMode", default: .singleWindow)
    static let focusMultiMonitor = Key<FocusMultiMonitorMode>("focusMultiMonitor", default: .independent)
    static let focusDesktopDetection = Key<Bool>("focusDesktopDetection", default: true)

    // Smart Pause
    static let smartPauseEnabled = Key<Bool>("smartPauseEnabled", default: true)
    static let smartPauseMeetings = Key<Bool>("smartPauseMeetings", default: true)
    static let smartPauseVideo = Key<Bool>("smartPauseVideo", default: true)
    static let smartPauseFullscreen = Key<Bool>("smartPauseFullscreen", default: true)
    static let smartPauseGaming = Key<Bool>("smartPauseGaming", default: true)
    /// Only switched on once calendar access has been granted.
    static let smartPauseCalendar = Key<Bool>("smartPauseCalendar", default: false)
    static let smartPauseDeepFocusApps = Key<Bool>("smartPauseDeepFocusApps", default: true)
    static let deepFocusAppRules = Key<[DeepFocusAppRule]>("deepFocusAppRules", default: [])
    /// Added by the user on top of `DictationFilter.builtInBundleIDs`.
    static let dictationAppBundleIDs = Key<[String]>("dictationAppBundleIDs", default: [])
    static let smartPauseCooldown = Key<TimeInterval>("smartPauseCooldown", default: 10)
    static let idlePauseEnabled = Key<Bool>("idlePauseEnabled", default: true)
    static let idleThreshold = Key<TimeInterval>("idleThreshold", default: 120)
    /// Being away this long counts as a natural break (never less than the break length).
    static let idleResetThreshold = Key<TimeInterval>("idleResetThreshold", default: 300)
    static let idleAskOnReturn = Key<Bool>("idleAskOnReturn", default: true)
    /// Wait longer before pausing while the user only scrolls now and then.
    static let smartIdleReadingDetection = Key<Bool>("smartIdleReadingDetection", default: true)

    // Scenes & Appearance
    static let selectedScene = Key<String>("selectedScene", default: BuiltInScenes.paperDusk.id)
    static let scenesEnabled = Key<Bool>("scenesEnabled", default: true)

    // Sound Effects
    static let breakStartSoundEnabled = Key<Bool>("breakStartSoundEnabled", default: false)
    static let breakEndSoundEnabled = Key<Bool>("breakEndSoundEnabled", default: false)
    static let breakSoundVolume = Key<Double>("breakSoundVolume", default: 0.7)
    static let ambientSoundEnabled = Key<Bool>("ambientSoundEnabled", default: true)
    static let ambientSoundVolume = Key<Double>("ambientSoundVolume", default: 0.5)

    // Custom audio file paths (empty = use default)
    static let customBreakStartSound = Key<String>("customBreakStartSound", default: "")
    static let customBreakEndSound = Key<String>("customBreakEndSound", default: "")
    static let customMusicPath = Key<String?>("customMusicPath", default: nil)

    // Background mode
    static let breakBackgroundMode = Key<BreakBackgroundMode>("breakBackgroundMode", default: .scene)
    static let customBackgroundImagePath = Key<String?>("customBackgroundImagePath", default: nil)

    // Break message
    static let breakMessageMode = Key<BreakMessageMode>("breakMessageMode", default: .default_)
    static let customBreakTitle = Key<String>("customBreakTitle", default: "")
    static let customBreakSubtitle = Key<String>("customBreakSubtitle", default: "")

    // Paper texture
    static let paperEnabled = Key<Bool>("paperEnabled", default: false)
    static let paperLightPreset = Key<PaperTexturePreset>("paperLightPreset", default: .classicMatte)
    static let paperDarkPreset = Key<PaperTexturePreset>("paperDarkPreset", default: .vellumMist)
    /// Keyed by "<preset>.<appearance>". Missing entries use the preset's own default.
    static let paperIntensities = Key<[String: Double]>("paperIntensities", default: [:])
    /// At most `paperMaxPinned` presets, in cycling order.
    static let paperPinnedPresets = Key<[PaperTexturePreset]>("paperPinnedPresets", default: [.classicMatte, .saddleLinen, .vellumMist])
    static let paperThemeMode = Key<PaperThemeMode>("paperThemeMode", default: .system)
    static let paperLightStartHour = Key<Int>("paperLightStartHour", default: 6)
    static let paperDarkStartHour = Key<Int>("paperDarkStartHour", default: 18)
    static let paperKeepMenuBarClean = Key<Bool>("paperKeepMenuBarClean", default: true)
    static let paperHideInScreenshots = Key<Bool>("paperHideInScreenshots", default: true)
    static let paperAppFilterMode = Key<PaperAppFilterMode>("paperAppFilterMode", default: .exclude)
    /// The App Store is excluded so nothing covers the system purchase sheet.
    static let paperExcludedApps = Key<[String]>("paperExcludedApps", default: ["com.apple.AppStore"])
    static let paperIncludedApps = Key<[String]>("paperIncludedApps", default: [])

    // Desk lamp
    static let deskLampEnabled = Key<Bool>("deskLampEnabled", default: false)
    static let deskLampConfig = Key<DeskLampConfig>("deskLampConfig", default: DeskLampPreset.quietAurora.config)
    static let deskLampDarkModeOnly = Key<Bool>("deskLampDarkModeOnly", default: false)

    // Nudges
    static let nudgesEnabled = Key<Bool>("nudgesEnabled", default: false)
    static let blinkNudgeEnabled = Key<Bool>("blinkNudgeEnabled", default: true)
    static let blinkNudgeInterval = Key<TimeInterval>("blinkNudgeInterval", default: 10 * 60)
    static let postureNudgeEnabled = Key<Bool>("postureNudgeEnabled", default: true)
    static let postureNudgeInterval = Key<TimeInterval>("postureNudgeInterval", default: 20 * 60)
    static let customNudges = Key<[NudgeItem]>("customNudges", default: [])
    static let nudgeResetAfterBreak = Key<Bool>("nudgeResetAfterBreak", default: true)
    static let nudgeHoldUntilDismissed = Key<Bool>("nudgeHoldUntilDismissed", default: false)
    static let nudgeSoundEnabled = Key<Bool>("nudgeSoundEnabled", default: false)
}

let paperMaxPinned = 3

enum PaperThemeMode: String, Defaults.Serializable, CaseIterable {
    case system = "system"
    case schedule = "schedule"
    case light = "light"
    case dark = "dark"
}

enum PaperAppFilterMode: String, Defaults.Serializable, CaseIterable {
    case exclude = "exclude" // everywhere except the listed apps
    case include = "include" // only in the listed apps
}

enum MenuBarDisplayOption: String, Defaults.Serializable, CaseIterable {
    case iconOnly = "iconOnly"
    case iconAndText = "iconAndText"
}

enum TimerDisplayStyle: String, Defaults.Serializable, CaseIterable {
    case shortMinutes = "shortMinutes"
    case fullTime = "fullTime"
}

enum SkipDifficulty: String, Defaults.Serializable, CaseIterable {
    case casual = "casual"
    case balanced = "balanced"
    case hardcore = "hardcore"
}

enum FocusHighlightMode: String, Defaults.Serializable, CaseIterable {
    case singleWindow = "singleWindow"
    case allAppWindows = "allAppWindows"
}

enum FocusMultiMonitorMode: String, Defaults.Serializable, CaseIterable {
    case independent = "independent"
    case primaryOnly = "primaryOnly"
}

enum BreakBackgroundMode: String, Defaults.Serializable, CaseIterable {
    case scene = "scene"          // One of our animated built-in scenes
    case wallpaper = "wallpaper"  // Current desktop wallpaper with blur
    case customImage = "custom"   // User-provided image
}

enum BreakMessageMode: String, Defaults.Serializable, CaseIterable {
    case default_ = "default"       // "Time to daydream"
    case randomQuote = "randomQuote" // Random from built-in quotes
    case custom = "custom"          // User-defined title & subtitle
}

extension KeyboardShortcuts.Name {
    static let toggleDaydreamer = Self("toggleDaydreamer")
    static let startBreakNow = Self("startBreakNow")
    static let toggleFocusOn = Self("toggleFocusOn")
    static let togglePaperTexture = Self("togglePaperTexture")
    static let cyclePaperTexture = Self("cyclePaperTexture")
    static let toggleDeskLamp = Self("toggleDeskLamp")
}
