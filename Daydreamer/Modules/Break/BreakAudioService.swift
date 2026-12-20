// Daydreamer/Modules/Break/BreakAudioService.swift
import AppKit
import AVFoundation
import Defaults

/// Manages break sound effects and ambient/music audio with fade in/out.
final class BreakAudioService {
    private var ambientPlayer: AVAudioPlayer?
    private var effectPlayer: AVAudioPlayer?
    private var fadeTimer: Timer?

    /// Duration of fade-in at break start (seconds)
    private let fadeInDuration: TimeInterval = 3.0
    /// Duration of fade-out at break end (seconds)
    private let fadeOutDuration: TimeInterval = 2.0
    /// Steps per second for smooth fade
    private let fadeStepsPerSecond: Double = 30

    // MARK: - Sound Effects

    func playReminder() {
        guard Defaults[.playReminderSound] else { return }
        playSystemSound(named: "Tink")
    }

    func playNudge() {
        guard Defaults[.nudgeSoundEnabled] else { return }
        playSystemSound(named: "Pop")
    }

    func playBreakStart() {
        guard Defaults[.breakStartSoundEnabled] else { return }
        if let customURL = breakStartSoundURL() {
            playEffect(url: customURL)
        } else {
            playSystemSound(named: "Blow")
        }
    }

    func playBreakEnd() {
        stopEffect() // a long custom start sound may still be playing
        guard Defaults[.breakEndSoundEnabled] else { return }
        if let customURL = breakEndSoundURL() {
            playEffect(url: customURL)
        } else {
            playSystemSound(named: "Glass")
        }
    }

    // MARK: - Ambient / Music Audio

    /// Start ambient audio with fade-in effect.
    func startAmbientAudio(fileName: String?) {
        guard Defaults[.ambientSoundEnabled] else { return }

        // Priority: custom file > scene audio > random from music library
        let url: URL?
        if let customPath = Defaults[.customMusicPath], !customPath.isEmpty {
            let customURL = URL(fileURLWithPath: customPath)
            url = FileManager.default.fileExists(atPath: customURL.path) ? customURL : nil
        } else if let fileName {
            url = Bundle.main.url(forResource: fileName, withExtension: nil)
        } else {
            // Random track from music library (bundled + user's Music folder)
            url = MusicProvider.shared.randomTrack()
        }

        guard let audioURL = url else { return }
        do {
            ambientPlayer = try AVAudioPlayer(contentsOf: audioURL)
            ambientPlayer?.numberOfLoops = -1 // loop forever
            ambientPlayer?.volume = 0 // start silent for fade-in
            ambientPlayer?.play()
            fadeIn()
        } catch {
            print("[BreakAudio] Failed to play ambient: \(error)")
        }
    }

    /// Stop ambient audio with fade-out effect. Sound effects are left playing.
    func stopAmbientAudio() {
        guard let player = ambientPlayer, player.isPlaying else {
            ambientPlayer = nil
            return
        }
        fadeOut {
            player.stop()
            self.ambientPlayer = nil
        }
    }

    func updateAmbientVolume() {
        let targetVolume = Float(Defaults[.ambientSoundVolume])
        // Only update if not mid-fade
        if fadeTimer == nil {
            ambientPlayer?.volume = targetVolume
        }
    }

    func stopEffect() {
        effectPlayer?.stop()
        effectPlayer = nil
    }

    // MARK: - Fade In / Out

    /// Volume, from 0 to 1, that sounds `progress` of the way through a fade. Loudness isn't perceived
    /// linearly, so this squares an S-curve that starts and ends gently.
    static func perceptualGain(progress: Double) -> Double {
        let t = min(max(progress, 0), 1)
        let eased = t * t * (3 - 2 * t)
        return eased * eased
    }

    private func fadeIn() {
        fadeTimer?.invalidate()
        let targetVolume = Float(Defaults[.ambientSoundVolume])
        let steps = Int(fadeInDuration * fadeStepsPerSecond)
        let interval = fadeInDuration / Double(steps)
        var currentStep = 0

        fadeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] timer in
            guard let self, let player = self.ambientPlayer else {
                timer.invalidate()
                return
            }
            currentStep += 1
            player.volume = targetVolume * Float(Self.perceptualGain(progress: Double(currentStep) / Double(steps)))
            if currentStep >= steps {
                player.volume = targetVolume
                timer.invalidate()
                self.fadeTimer = nil
            }
        }
    }

    private func fadeOut(completion: @escaping () -> Void) {
        fadeTimer?.invalidate()
        guard let player = ambientPlayer else {
            completion()
            return
        }
        let startVolume = player.volume
        let steps = Int(fadeOutDuration * fadeStepsPerSecond)
        let interval = fadeOutDuration / Double(steps)
        var currentStep = 0

        fadeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] timer in
            currentStep += 1
            player.volume = startVolume * Float(Self.perceptualGain(progress: 1 - Double(currentStep) / Double(steps)))
            if currentStep >= steps {
                player.volume = 0
                timer.invalidate()
                self?.fadeTimer = nil
                completion()
            }
        }
    }

    // MARK: - Custom Sound Files

    private func breakStartSoundURL() -> URL? {
        let path = Defaults[.customBreakStartSound]
        guard !path.isEmpty else { return nil }
        let url = URL(fileURLWithPath: path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func breakEndSoundURL() -> URL? {
        let path = Defaults[.customBreakEndSound]
        guard !path.isEmpty else { return nil }
        let url = URL(fileURLWithPath: path)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private func playEffect(url: URL) {
        do {
            effectPlayer = try AVAudioPlayer(contentsOf: url)
            effectPlayer?.volume = Float(Defaults[.breakSoundVolume])
            effectPlayer?.play()
        } catch {
            print("[BreakAudio] Failed to play effect: \(error)")
        }
    }

    private func playSystemSound(named name: String) {
        guard let sound = NSSound(named: NSSound.Name(name)) else { return }
        sound.volume = Float(Defaults[.breakSoundVolume])
        sound.play()
    }
}
