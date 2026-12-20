import XCTest
@testable import Daydreamer

final class VideoPlaybackDetectorTests: XCTestCase {
    private func isVideo(_ process: String, _ bundleID: String? = nil, named name: String? = nil, type: String = "PreventUserIdleDisplaySleep") -> Bool {
        VideoPlaybackDetector.isVideoAssertion(assertionType: type, assertionName: name, processName: process, bundleID: bundleID)
    }

    func test_keepAwakeTools_areNotVideo() {
        XCTAssertFalse(isVideo("Mole", named: "Mole Keep Screen On"))
        XCTAssertFalse(isVideo("caffeinate", named: "caffeinate command-line tool"))
        XCTAssertFalse(isVideo("Amphetamine", "com.if.Amphetamine"))
        XCTAssertFalse(isVideo("Caffeine", "com.intelliscapesolutions.caffeine"))
        XCTAssertFalse(isVideo("KeepingYouAwake", "info.marcel-dierkes.KeepingYouAwake"))
        for process in ["Lungo", "Owly", "Jiggler", "Wimoweh", "Theine", "pmset", "NoSleep", "ScreenSaverEngine", "AMPHETAMINE Helper"] {
            XCTAssertFalse(isVideo(process), process)
        }
        XCTAssertFalse(isVideo("Renamed", "com.if.Amphetamine"), "Recognized by bundle ID alone")
    }

    func test_unknownApp_isJudgedByAssertionName() {
        for name in ["Keep Screen On", "keep awake", "Stay Awake session", "Keep Display Awake", "Prevent user idle sleep", "Art Mode"] {
            XCTAssertFalse(isVideo("SomeTool", "com.example.tool", named: name), name)
        }
        XCTAssertTrue(isVideo("SomePlayer", "com.example.player", named: "Playing movie"))
        XCTAssertTrue(isVideo("SomePlayer", "com.example.player"))
    }

    func test_musicAndSystemProcesses_areNotVideo() {
        XCTAssertFalse(isVideo("Spotify", "com.spotify.client"))
        XCTAssertFalse(isVideo("WindowServer"))
        XCTAssertFalse(isVideo("Daydreamer", "com.awesomemacapp.daydreamer"))
    }

    func test_browsers_areVideo() {
        let browsers = [
            ("Google Chrome", "com.google.Chrome"), ("Safari", "com.apple.Safari"), ("Arc", "company.thebrowser.Browser"),
            ("firefox", "org.mozilla.firefox"), ("Brave Browser", "com.brave.Browser"), ("Microsoft Edge", "com.microsoft.edgemac"),
        ]
        for (process, bundleID) in browsers {
            for name in ["Video Wake Lock", "Playing video", "WebRTC has active PeerConnections"] {
                XCTAssertTrue(isVideo(process, bundleID, named: name), "\(process): \(name)")
            }
        }
    }

    func test_videoPlayers_areVideo_whateverTheAssertionName() {
        let players = [
            ("IINA", "com.colliderli.iina"), ("VLC", "org.videolan.vlc"), ("QuickTime Player", "com.apple.QuickTimePlayerX"),
            ("TV", "com.apple.TV"), ("Infuse", "com.firecore.infuse"), ("mpv", nil), ("Plex", "tv.plex.desktop"),
        ]
        for (process, bundleID) in players {
            XCTAssertTrue(isVideo(process, bundleID), process)
            XCTAssertTrue(isVideo(process, bundleID, named: "Prevent user idle display sleep"), process)
        }
    }

    func test_assertionsThatAllowDisplaySleep_areNotVideo() {
        XCTAssertFalse(isVideo("Google Chrome", "com.google.Chrome", named: "WebRTC has active PeerConnections", type: "NoIdleSleepAssertion"))
    }
}
