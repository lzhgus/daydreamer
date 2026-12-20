// Daydreamer/Scenes/BreakScene.swift
import Foundation

/// A break screen background, drawn by the fragment function in `BreakShaders.metal` named after its `id`.
struct BreakScene: Identifiable {
    let id: String
    let name: String
    let icon: String                    // SF Symbol name
    /// 3 stops, top left to bottom right. Shown when Metal isn't available.
    let gradientColors: [(r: Double, g: Double, b: Double)]
    var ambientAudioFile: String? = nil // Bundle resource name (nil = shuffle the music library)
}
