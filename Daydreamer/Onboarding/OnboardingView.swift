import AppKit
import SwiftUI
import Defaults

/// Decides whether this launch is someone's first.
enum OnboardingPolicy {
    static func shouldShow(
        hasCompleted: Bool = Defaults[.hasCompletedOnboarding],
        storedSettings: [String: Any] = storedSettings(),
        isTesting: Bool = NSClassFromString("XCTestCase") != nil
    ) -> Bool {
        !hasCompleted && !isTesting && !isExistingUser(storedSettings)
    }

    /// Anyone who has ever changed one of the main settings used Daydreamer before onboarding existed.
    static func isExistingUser(_ storedSettings: [String: Any]) -> Bool {
        let keys: [Defaults.Keys] = [
            .workDuration, .breakDuration, .longBreakEnabled, .longBreakDuration, .skipDifficulty,
            .launchAtLogin, .menuBarDisplayOption, .selectedScene, .focusOnEnabled, .focusIntensity,
            .smartPauseEnabled, .officeHoursEnabled, .paperEnabled, .deskLampEnabled,
        ]
        return keys.contains { storedSettings[$0.name] != nil }
    }

    /// Only values actually saved. `UserDefaults.object(forKey:)` would also return the defaults
    /// that the Defaults package registers, making everyone look like an existing user.
    static func storedSettings(in defaults: UserDefaults = .standard, domain: String? = Bundle.main.bundleIdentifier) -> [String: Any] {
        domain.flatMap(defaults.persistentDomain(forName:)) ?? [:]
    }
}

/// The choices made during onboarding. Nothing is saved until the user finishes.
struct OnboardingChoices {
    var workDuration: TimeInterval = 20 * 60
    var breakDuration: TimeInterval = 20
    var usesPaper = false
    var usesNudges = false

    func save() {
        Defaults[.workDuration] = workDuration
        Defaults[.breakDuration] = breakDuration
        Defaults[.paperEnabled] = usesPaper
        Defaults[.nudgesEnabled] = usesNudges
    }
}

@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var onFinish: (() -> Void)?

    /// `onFinish` is called once, also when the user just closes the window to keep the defaults.
    func show(onFinish: @escaping () -> Void) {
        self.onFinish = onFinish
        let view = OnboardingView { [weak self] choices in
            choices.save()
            self?.window?.close()
        }
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Welcome to Daydreamer"
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.window = window
    }

    func windowWillClose(_ notification: Notification) {
        Defaults[.hasCompletedOnboarding] = true
        window = nil
        onFinish?()
        onFinish = nil
    }
}

struct OnboardingView: View {
    let onFinish: (OnboardingChoices) -> Void

    @State var isChoosing = false
    @State private var choices = OnboardingChoices()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if isChoosing {
                schedule.transition(step(from: .trailing))
            } else {
                welcome.transition(step(from: .leading))
            }
        }
        .padding(36)
        .frame(width: 440, height: 400)
        .background {
            BreakSceneBackground(scene: BuiltInScenes.paperDusk)
                .overlay(DaydreamerTheme.charcoal.opacity(0.35))
                .ignoresSafeArea()
        }
        .tint(DaydreamerTheme.accentAmber)
        .preferredColorScheme(.dark)
    }

    private func step(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .offset(x: edge == .leading ? -36 : 36))
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                .accessibilityHidden(true)
            Text("Daydreamer").font(.largeTitle.weight(.semibold))
            Text("Paper-soft display · Focus dimming · Smart eye breaks")
                .foregroundStyle(.secondary)
            Spacer()
            mainButton("Continue") { withAnimation(DaydreamerTheme.spring) { isChoosing = true } }
        }
    }

    private var schedule: some View {
        VStack(spacing: 18) {
            Text("Set your rhythm").font(.title.weight(.semibold))
            Form {
                Picker("Work for", selection: $choices.workDuration) {
                    ForEach([15, 20, 25, 30, 45, 60], id: \.self) { Text("\($0) minutes").tag(TimeInterval($0 * 60)) }
                }
                Picker("Then rest for", selection: $choices.breakDuration) {
                    Text("20 seconds").tag(TimeInterval(20))
                    Text("30 seconds").tag(TimeInterval(30))
                    Text("1 minute").tag(TimeInterval(60))
                    Text("2 minutes").tag(TimeInterval(120))
                    Text("5 minutes").tag(TimeInterval(300))
                }
                Toggle("Try subtle paper texture", isOn: $choices.usesPaper)
                Toggle("Enable gentle blink/posture nudges", isOn: $choices.usesNudges)
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .scrollDisabled(true)
            Text("You can change all of this later in Settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
            mainButton("Start Daydreamer") { onFinish(choices) }
        }
    }

    private func mainButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 14, weight: .semibold)).frame(minWidth: 160).padding(.vertical, 3)
        }
        .buttonStyle(WarmButtonStyle(isProminent: true))
        .keyboardShortcut(.defaultAction)
    }
}
