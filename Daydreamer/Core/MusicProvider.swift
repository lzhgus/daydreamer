import Foundation

/// Provides break music from the bundled track plus any audio files the user
/// drops into `~/Library/Application Support/Daydreamer/Music`. Fully offline.
final class MusicProvider {
    static let shared = MusicProvider()

    static let defaultMusicDirectory = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        .appendingPathComponent("Daydreamer/Music")

    private static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac"]

    private let musicDirectory: URL
    private let bundledTracks: [URL]
    private var playedTracks: Set<URL> = []

    static func defaultBundledTracks(bundle: Bundle = .main) -> [URL] {
        let urls = (bundle.urls(forResourcesWithExtension: "m4a", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("break-ambient-") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if !urls.isEmpty { return urls }
        return [bundle.url(forResource: "default-break-music", withExtension: "mp3")].compactMap { $0 }
    }

    init(
        musicDirectory: URL = MusicProvider.defaultMusicDirectory,
        bundledTracks: [URL] = MusicProvider.defaultBundledTracks()
    ) {
        self.musicDirectory = musicDirectory
        self.bundledTracks = bundledTracks
        // Create the folder up front so users have somewhere to drop their files.
        try? FileManager.default.createDirectory(at: musicDirectory, withIntermediateDirectories: true)
    }

    /// Get a random track URL, cycling through all before repeating.
    /// The folder is rescanned each time, so added files are picked up without a relaunch.
    func randomTrack() -> URL? {
        let tracks = availableTracks()
        var unplayed = tracks.filter { !playedTracks.contains($0) }
        if unplayed.isEmpty {
            playedTracks.removeAll()
            unplayed = tracks
        }
        guard let track = unplayed.randomElement() else { return nil }
        playedTracks.insert(track)
        return track
    }

    func availableTracks() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: musicDirectory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )) ?? []
        let userTracks = files.filter { Self.audioExtensions.contains($0.pathExtension.lowercased()) }
        return bundledTracks + userTracks
    }
}
