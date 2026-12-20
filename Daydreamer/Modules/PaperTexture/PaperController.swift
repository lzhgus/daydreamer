import AppKit
import Combine
import Defaults

/// Shown instead of the stored settings while the pointer rests on a texture or lamp.
enum PaperPreviewOverride: Equatable {
    case texture(PaperTexturePreset, PaperAppearance)
    case lamp(DeskLampConfig)
}

/// What belongs on screen, before any texture is rendered.
struct PaperPlan: Equatable {
    struct Texture: Equatable {
        var preset: PaperTexturePreset
        var appearance: PaperAppearance
        var opacity: Double
    }

    /// Nil when the paper is off.
    var texture: Texture?
    /// Nil when the lamp is off.
    var lamp: DeskLampConfig?

    var isEmpty: Bool { texture == nil && lamp == nil }

    /// A preview replaces its own half, even if that is off, and leaves the other as it is.
    func previewing(
        _ preview: PaperPreviewOverride?, intensity: (PaperTexturePreset, PaperAppearance) -> Double
    ) -> PaperPlan {
        var plan = self
        switch preview {
        case .texture(let preset, let appearance):
            plan.texture = Texture(preset: preset, appearance: appearance, opacity: intensity(preset, appearance))
        case .lamp(let config):
            plan.lamp = config
        case nil:
            break
        }
        return plan
    }
}

/// Decides what the paper overlay shows, from settings, theme, frontmost app and breaks.
/// Entirely event-driven: no polling and no Accessibility permission.
@MainActor
final class PaperController {
    private static let fadeDuration: TimeInterval = 0.35
    private static let previewFadeDuration: TimeInterval = 0.22
    /// How long the pointer must rest before the preview changes, so passing over cards doesn't flicker.
    private static let hoverDelay = Duration.milliseconds(120)

    /// The app the user is working in. Never Daydreamer itself.
    private(set) var frontmostApp: NSRunningApplication?

    /// Hides the overlay while a break screen is up.
    var isSuspended = false {
        didSet {
            // Hide at once: the break screen shares the overlay's window level.
            if isSuspended != oldValue { refresh(duration: isSuspended ? 0 : Self.fadeDuration) }
        }
    }

    /// Never stored.
    private(set) var previewOverride: PaperPreviewOverride?
    /// What the pointer is on. Becomes the preview after `hoverDelay`.
    private var hovered: PaperPreviewOverride?
    private var hoverTask: Task<Void, Never>?

    private let overlays = PaperOverlayManager()
    private let generator = PaperTextureGenerator.shared
    private var cancellables = Set<AnyCancellable>()
    private var scheduleTimer: Timer?
    private var loadTask: Task<Void, Never>?

    func start() {
        noteActivated(NSWorkspace.shared.frontmostApplication)
        observeSettings()
        observeSystem()
        refresh(duration: Self.fadeDuration)
    }

    // MARK: - Actions

    func togglePaper() { Defaults[.paperEnabled].toggle() }

    func toggleLamp() { Defaults[.deskLampEnabled].toggle() }

    func cyclePreset() {
        let appearance = Self.currentAppearance()
        Self.setPreset(Self.nextPreset(after: Self.preset(for: appearance), pinned: Defaults[.paperPinnedPresets]), for: appearance)
    }

    var isAllowedInFrontmostApp: Bool { Self.isAllowed(frontmostApp?.bundleIdentifier) }

    func toggleFrontmostApp() {
        guard let id = frontmostApp?.bundleIdentifier else { return }
        // In both modes the paper flips for an app when its list membership does.
        let key: Defaults.Key<[String]> = Defaults[.paperAppFilterMode] == .exclude ? .paperExcludedApps : .paperIncludedApps
        if Defaults[key].contains(id) {
            Defaults[key].removeAll { $0 == id }
        } else {
            Defaults[key].append(id)
        }
    }

    // MARK: - Preview

    /// Show something other than the stored settings, at once. Nil goes back to them.
    func setPreview(_ override: PaperPreviewOverride?) {
        hoverTask?.cancel()
        hoverTask = nil
        hovered = override
        guard override != previewOverride else { return }
        previewOverride = override
        refresh(duration: Self.previewFadeDuration)
    }

    /// Preview whatever the pointer rests on. Call with every hover change of every card.
    func hover(_ override: PaperPreviewOverride, isHovering: Bool) {
        if isHovering {
            hovered = override
        } else if hovered == override {
            hovered = nil
        } else {
            return // the pointer is already on another card
        }
        hoverTask?.cancel()
        hoverTask = Task { [weak self] in
            try? await Task.sleep(for: Self.hoverDelay)
            guard !Task.isCancelled, let self else { return }
            self.setPreview(self.hovered)
        }
    }

    // MARK: - Rules

    nonisolated static func appearance(mode: PaperThemeMode, systemIsDark: Bool, hour: Int, lightStart: Int, darkStart: Int) -> PaperAppearance {
        switch mode {
        case .light: return .light
        case .dark: return .dark
        case .system: return systemIsDark ? .dark : .light
        case .schedule:
            let isLight = lightStart <= darkStart
                ? (lightStart..<darkStart).contains(hour)
                : hour >= lightStart || hour < darkStart // light period spans midnight
            return isLight ? .light : .dark
        }
    }

    nonisolated static func isAllowed(_ bundleID: String?, mode: PaperAppFilterMode, excluded: [String], included: [String]) -> Bool {
        switch mode {
        case .exclude: return !(bundleID.map(excluded.contains) ?? false)
        case .include: return bundleID.map(included.contains) ?? false
        }
    }

    /// The next pinned preset, or the next of all presets when nothing is pinned.
    nonisolated static func nextPreset(after current: PaperTexturePreset, pinned: [PaperTexturePreset]) -> PaperTexturePreset {
        let candidates = pinned.isEmpty ? PaperTexturePreset.allCases : pinned
        guard let index = candidates.firstIndex(of: current) else { return candidates[0] }
        return candidates[(index + 1) % candidates.count]
    }

    // MARK: - Stored state

    static func currentAppearance() -> PaperAppearance {
        appearance(
            mode: Defaults[.paperThemeMode],
            systemIsDark: NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua,
            hour: Calendar.current.component(.hour, from: Date()),
            lightStart: Defaults[.paperLightStartHour],
            darkStart: Defaults[.paperDarkStartHour]
        )
    }

    static func preset(for appearance: PaperAppearance) -> PaperTexturePreset {
        Defaults[appearance == .light ? .paperLightPreset : .paperDarkPreset]
    }

    static func setPreset(_ preset: PaperTexturePreset, for appearance: PaperAppearance) {
        Defaults[appearance == .light ? .paperLightPreset : .paperDarkPreset] = preset
    }

    static func intensity(of preset: PaperTexturePreset, for appearance: PaperAppearance) -> Double {
        Defaults[.paperIntensities][intensityKey(preset, appearance)] ?? preset.defaultIntensity(for: appearance)
    }

    static func setIntensity(_ intensity: Double, of preset: PaperTexturePreset, for appearance: PaperAppearance) {
        Defaults[.paperIntensities][intensityKey(preset, appearance)] = intensity
    }

    private static func intensityKey(_ preset: PaperTexturePreset, _ appearance: PaperAppearance) -> String {
        "\(preset.rawValue).\(appearance.rawValue)"
    }

    private static func isAllowed(_ bundleID: String?) -> Bool {
        isAllowed(
            bundleID,
            mode: Defaults[.paperAppFilterMode],
            excluded: Defaults[.paperExcludedApps],
            included: Defaults[.paperIncludedApps]
        )
    }

    // MARK: - Display

    /// What the stored settings ask for.
    private var storedPlan: PaperPlan {
        guard isAllowedInFrontmostApp else { return PaperPlan() }
        let appearance = Self.currentAppearance()
        let preset = Self.preset(for: appearance)
        let isLampOn = Defaults[.deskLampEnabled] && (appearance == .dark || !Defaults[.deskLampDarkModeOnly])
        return PaperPlan(
            texture: Defaults[.paperEnabled]
                ? .init(preset: preset, appearance: appearance, opacity: Self.intensity(of: preset, for: appearance))
                : nil,
            lamp: isLampOn ? Defaults[.deskLampConfig] : nil
        )
    }

    /// The stored settings with the preview on top.
    var plan: PaperPlan {
        storedPlan.previewing(previewOverride) { Self.intensity(of: $0, for: $1) }
    }

    private func refresh(duration: TimeInterval) {
        loadTask?.cancel()
        scheduleNextThemeChange()

        let plan = plan
        guard !isSuspended, !plan.isEmpty else {
            overlays.hide(duration: duration)
            return
        }

        var content = PaperOverlayContent(tile: nil, tileOpacity: plan.texture?.opacity ?? 0, lamp: plan.lamp)
        guard let texture = plan.texture else {
            overlays.show(content, duration: duration)
            return
        }
        let (preset, appearance) = (texture.preset, texture.appearance)
        if let tile = generator.cachedTile(preset, appearance) {
            content.tile = tile
            overlays.show(content, duration: duration)
            return
        }
        loadTask = Task { [weak self, generator, content] in
            guard let tile = await generator.tile(preset, appearance), !Task.isCancelled, let self else { return }
            var content = content
            content.tile = tile
            self.overlays.show(content, duration: duration)
            // Likely next: the cycle shortcut, or a switch between light and dark.
            generator.prewarm(Defaults[.paperPinnedPresets], appearance)
            let other: PaperAppearance = appearance == .light ? .dark : .light
            generator.prewarm([Self.preset(for: other)], other)
        }
    }

    /// One-shot timer for the next light/dark boundary; nothing runs in between.
    private func scheduleNextThemeChange() {
        scheduleTimer?.invalidate()
        scheduleTimer = nil
        guard Defaults[.paperThemeMode] == .schedule, Defaults[.paperEnabled] || Defaults[.deskLampEnabled] else { return }
        let next = [Defaults[.paperLightStartHour], Defaults[.paperDarkStartHour]]
            .compactMap { Calendar.current.nextDate(after: Date(), matching: DateComponents(hour: $0, minute: 0, second: 0), matchingPolicy: .nextTime) }
            .min()
        guard let next else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh(duration: Self.fadeDuration) }
        }
        RunLoop.main.add(timer, forMode: .common)
        scheduleTimer = timer
    }

    // MARK: - Observation

    private func noteActivated(_ app: NSRunningApplication?) {
        guard let app, app != .current else { return }
        frontmostApp = app
    }

    private func observeSettings() {
        // No animation here: the strength slider must feel instant.
        Defaults.publisher(.paperIntensities, options: [])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh(duration: 0) }
            .store(in: &cancellables)

        Defaults.publisher(
            keys: .paperEnabled, .paperLightPreset, .paperDarkPreset,
            .paperThemeMode, .paperLightStartHour, .paperDarkStartHour,
            .paperAppFilterMode, .paperExcludedApps, .paperIncludedApps,
            .deskLampEnabled, .deskLampConfig, .deskLampDarkModeOnly,
            options: []
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in self?.refresh(duration: Self.fadeDuration) }
        .store(in: &cancellables)

        Defaults.publisher(keys: .paperKeepMenuBarClean, .paperHideInScreenshots, options: [])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.overlays.syncScreens() }
            .store(in: &cancellables)
    }

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .sink { [weak self] notification in
                guard let self else { return }
                self.noteActivated(notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
                self.refresh(duration: Self.fadeDuration)
            }
            .store(in: &cancellables)

        // Timers don't advance during sleep, and the clock or time zone can change under them.
        workspace.publisher(for: NSWorkspace.didWakeNotification)
            .merge(
                with: NotificationCenter.default.publisher(for: .NSSystemClockDidChange),
                NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)
            )
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh(duration: Self.fadeDuration) }
            .store(in: &cancellables)

        NSApp.publisher(for: \.effectiveAppearance)
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh(duration: Self.fadeDuration) }
            .store(in: &cancellables)
    }
}
