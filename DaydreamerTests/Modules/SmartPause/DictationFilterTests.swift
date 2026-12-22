import XCTest
@testable import Daydreamer

final class DictationFilterTests: XCTestCase {
    private let dock = ["company.thebrowser.dia", "us.zoom.xos", "com.apple.Safari", "now.typeless.desktop", "org.mozilla.firefox"]

    private func calling(_ recording: [String?], dock: [String]? = nil, user: [String] = []) -> [String] {
        DictationFilter.callingApps(recordingBundleIDs: recording, regularAppBundleIDs: dock ?? self.dock, userBundleIDs: user)
    }

    // MARK: - Not a call

    /// The reported case: Typeless and a system audio tap were recording, Safari wasn't, and the timer
    /// stayed paused "on a call on Safari".
    func test_systemAudioTapAndDictation_areNotACall() {
        XCTAssertEqual(calling(["com.apple.MediaRemoteUIService"]), [])
        XCTAssertEqual(calling(["now.typeless.desktop.helper", "com.apple.MediaRemoteUIService", nil]), [])
    }

    func test_dictationAlone_isNotACall() {
        let everyDictationApp = dock + Array(DictationFilter.builtInBundleIDs)
        for id in DictationFilter.builtInBundleIDs {
            XCTAssertEqual(calling([id], dock: everyDictationApp), [], id)
        }
        XCTAssertEqual(calling(["com.electron.wispr-flow.helper", "APP.SPOKENLY"], dock: everyDictationApp), [])
    }

    func test_backgroundAndUnidentifiedRecorders_areNotACall() {
        XCTAssertEqual(calling([nil, "com.example.menubar-recorder"]), [])
        XCTAssertEqual(calling([]), [])
    }

    func test_browserEngine_withoutItsBrowserRunning_isNotACall() {
        XCTAssertEqual(calling(["com.apple.WebKit.GPU"], dock: ["company.thebrowser.dia"]), [])
    }

    // MARK: - Calls, named after the app actually recording

    func test_callApps_areCalls() {
        XCTAssertEqual(calling(["us.zoom.xos"]), ["us.zoom.xos"])
        XCTAssertEqual(calling(["now.typeless.desktop", "us.zoom.xos"]), ["us.zoom.xos"], "A call during dictation")
    }

    func test_helperProcesses_countForTheirApp() {
        XCTAssertEqual(calling(["company.thebrowser.dia.helper"]), ["company.thebrowser.dia"], "Not Safari, which is also running")
        XCTAssertEqual(calling(["com.apple.WebKit.GPU"]), ["com.apple.Safari"])
        XCTAssertEqual(calling(["org.mozilla.plugincontainer"]), ["org.mozilla.firefox"])
    }

    func test_lookalikeBundleID_isNeitherDictationNorItsLookalike() {
        XCTAssertFalse(DictationFilter.isDictationApp("app.spokenlyother"))
        XCTAssertEqual(calling(["us.zoom.xosother"]), [])
    }

    func test_userAddedDictationApp() {
        let dock = ["com.example.dictate"]
        XCTAssertEqual(calling(["com.example.dictate"], dock: dock), ["com.example.dictate"])
        XCTAssertEqual(calling(["com.example.dictate"], dock: dock, user: ["com.example.Dictate"]), [])
    }

    func test_musicPlayersAndEditors_areNotVideoPlayback() {
        for id in ["com.apple.Music", "com.spotify.client.helper", "com.apple.FinalCut", "com.blackmagic-design.DaVinciResolveLite", "com.adobe.PremierePro.25"] {
            XCTAssertTrue(VideoPlaybackDetector.isNonVideoApp(id), id)
        }
        for id in ["com.apple.Safari", "com.apple.TV", "org.videolan.vlc"] {
            XCTAssertFalse(VideoPlaybackDetector.isNonVideoApp(id), id)
        }
    }
}
