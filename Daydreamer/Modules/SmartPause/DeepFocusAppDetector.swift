import AppKit
import Combine
import Defaults

enum DeepFocusCondition: String, Codable, CaseIterable {
    case whenOpen
    case whenFrontmost
    case whenFrontmostFullscreen
}

/// Pause the timer while a chosen app is in use. At most one rule per app.
struct DeepFocusAppRule: Codable, Equatable, Identifiable, Defaults.Serializable {
    let bundleID: String
    let appName: String
    var condition: DeepFocusCondition = .whenFrontmost

    var id: String { bundleID }

    func matches(runningBundleIDs: Set<String>, frontmostBundleID: String?, isFrontmostFullscreen: Bool) -> Bool {
        switch condition {
        case .whenOpen: return runningBundleIDs.contains(bundleID)
        case .whenFrontmost: return frontmostBundleID == bundleID
        case .whenFrontmostFullscreen: return frontmostBundleID == bundleID && isFrontmostFullscreen
        }
    }
}

/// Applies the user's app rules. Driven by workspace notifications only: no polling and
/// no Accessibility permission.
final class DeepFocusAppDetector: ActivityDetector {
    let activityType: ActivityType = .deepFocusApp
    var activityPublisher: AnyPublisher<DetectedActivity?, Never> {
        $currentActivity.eraseToAnyPublisher()
    }
    var rules: [DeepFocusAppRule] = []

    @Published private var currentActivity: DetectedActivity?
    private var cancellables = Set<AnyCancellable>()

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        let changes = Publishers.MergeMany([
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
        ].map { center.publisher(for: $0) })
        changes
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        // Check again once the fullscreen animation is over and the window has its final size.
        changes
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
            .store(in: &cancellables)
        refresh()
    }

    func stop() {
        cancellables.removeAll()
        currentActivity = nil
    }

    private func refresh() {
        let running = NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }
        let frontmost = NSWorkspace.shared.frontmostApplication
        let needsFullscreen = rules.contains { $0.condition == .whenFrontmostFullscreen && $0.bundleID == frontmost?.bundleIdentifier }
        let isFullscreen = needsFullscreen && (frontmost.map(FullscreenDetector.isFullscreen) ?? false)
        let runningIDs = Set(running.compactMap(\.bundleIdentifier))

        let match = rules.first {
            $0.matches(runningBundleIDs: runningIDs, frontmostBundleID: frontmost?.bundleIdentifier, isFrontmostFullscreen: isFullscreen)
        }
        if currentActivity?.appName != match?.appName {
            currentActivity = match.map { DetectedActivity(type: .deepFocusApp, appName: $0.appName, startedAt: Date()) }
        }
    }
}
