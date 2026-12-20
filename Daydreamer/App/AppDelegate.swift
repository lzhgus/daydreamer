import AppKit
import CoreText
import Sparkle

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let coordinator = AppCoordinator()
    private var updaterController: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        registerCustomFonts()

        // When hosting unit tests, don't start real timers, detectors or overlays.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }

        _ = QuoteProvider.shared
        _ = MusicProvider.shared

        // Sparkle shows an error alert if started without a feed, so only distributions
        // that add SUFeedURL to Info.plist get auto-updates.
        if Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil {
            updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        }

        coordinator.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.prepareToQuit()
    }

    private func registerCustomFonts() {
        let fontNames = ["GreatVibes-Regular"]
        for name in fontNames {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}
