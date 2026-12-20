import XCTest
@testable import Daydreamer

final class DictationFilterTests: XCTestCase {
    func test_dictationAlone_isNotAMeeting() {
        for id in DictationFilter.builtInBundleIDs {
            XCTAssertFalse(DictationFilter.isMeeting(recordingBundleIDs: [id]), id)
        }
        XCTAssertFalse(DictationFilter.isMeeting(recordingBundleIDs: ["com.electron.wispr-flow.helper", "APP.SPOKENLY"]))
    }

    func test_callDuringDictation_isAMeeting() {
        XCTAssertTrue(DictationFilter.isMeeting(recordingBundleIDs: ["app.spokenly", "us.zoom.xos"]))
        XCTAssertTrue(DictationFilter.isMeeting(recordingBundleIDs: ["app.spokenly", nil]), "Unidentified process")
    }

    func test_lookalikeBundleID_isNotDictation() {
        XCTAssertFalse(DictationFilter.isDictationApp("app.spokenlyother"))
    }

    func test_userAddedApp() {
        XCTAssertTrue(DictationFilter.isMeeting(recordingBundleIDs: ["com.example.dictate"]))
        XCTAssertFalse(DictationFilter.isMeeting(recordingBundleIDs: ["com.example.dictate"], userBundleIDs: ["com.example.Dictate"]))
    }

    func test_unknownRecorder_countsAsMeeting_butNobodyRecordingDoesNot() {
        XCTAssertTrue(DictationFilter.isMeeting(recordingBundleIDs: nil))
        XCTAssertFalse(DictationFilter.isMeeting(recordingBundleIDs: []))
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
