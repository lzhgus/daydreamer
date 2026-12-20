import XCTest
@testable import Daydreamer

final class OfflineContentTests: XCTestCase {
    private var musicDirectory: URL!

    override func setUpWithError() throws {
        musicDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: musicDirectory)
    }

    private func addFile(_ name: String) throws {
        try Data().write(to: musicDirectory.appendingPathComponent(name))
    }

    // MARK: - Quotes

    func test_quotes_loadFromBundleAndCycleWithoutRepeats() {
        let provider = QuoteProvider()
        XCTAssertFalse(provider.quotes.isEmpty)
        let drawn = provider.quotes.compactMap { _ in provider.randomQuote() }
        XCTAssertEqual(drawn.map(\.text).sorted(), provider.quotes.map(\.text).sorted())
        XCTAssertNotNil(provider.randomQuote(), "Starts a new cycle")
    }

    func test_quotes_missingFile_returnsNil() {
        XCTAssertNil(QuoteProvider(url: nil).randomQuote())
    }

    // MARK: - Music

    func test_music_bundledTracksAreAvailableAndCycleWithoutRepeats() {
        let provider = MusicProvider(musicDirectory: musicDirectory)
        let expected = Set((1...6).map { String(format: "break-ambient-%02d.m4a", $0) })
        let drawn = (0..<6).compactMap { _ in provider.randomTrack()?.lastPathComponent }
        XCTAssertEqual(Set(drawn), expected)
        XCTAssertNotNil(provider.randomTrack(), "Starts a new cycle")
    }

    func test_music_picksUpUserAudioFilesAndCyclesWithoutRepeats() throws {
        let provider = MusicProvider(musicDirectory: musicDirectory, bundledTracks: [])
        try ["a.mp3", "b.M4A", "c.wav", "notes.txt", "manifest.json"].forEach(addFile)
        let drawn = (0..<3).compactMap { _ in provider.randomTrack()?.lastPathComponent }
        XCTAssertEqual(Set(drawn), ["a.mp3", "b.M4A", "c.wav"])
    }

    func test_music_noTracks_returnsNil() {
        XCTAssertNil(MusicProvider(musicDirectory: musicDirectory, bundledTracks: []).randomTrack())
    }
}
