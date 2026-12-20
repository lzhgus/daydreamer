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

        #if !DEBUG
        // Sparkle shows an error alert if started without a feed or key, for example in a fork that removed them.
        let isUpdaterConfigured = ["SUFeedURL", "SUPublicEDKey"].allSatisfy {
            (Bundle.main.object(forInfoDictionaryKey: $0) as? String)?.isEmpty == false
        }
        if isUpdaterConfigured {
            updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        }
        #endif

        coordinator.start(onCheckForUpdates: updaterController.map { updater in { updater.checkForUpdates(nil) } })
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
