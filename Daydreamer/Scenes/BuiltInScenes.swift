// Daydreamer/Scenes/BuiltInScenes.swift
import Foundation

enum BuiltInScenes {
    static let all: [BreakScene] = [paperDusk, auroraVeil, silkSunset, forestShafts, starryDrift, rainyGlass]

    /// Scenes from before 2.0, whose IDs may still be stored in settings.
    private static let renamed = [
        "rainyNight": "rainyGlass",
        "sunsetBeach": "silkSunset",
        "forestMorning": "forestShafts",
        "starryNight": "starryDrift",
    ]

    static func find(id: String) -> BreakScene? {
        let currentID = renamed[id] ?? id
        return all.first(where: { $0.id == currentID })
    }

    static let paperDusk = BreakScene(
        id: "paperDusk",
        name: "Paper Dusk",
        icon: "lamp.desk.fill",
        gradientColors: [(r: 0.36, g: 0.25, b: 0.16), (r: 0.19, g: 0.14, b: 0.10), (r: 0.09, g: 0.07, b: 0.06)]
    )

    static let auroraVeil = BreakScene(
        id: "auroraVeil",
        name: "Aurora Veil",
        icon: "wind",
        gradientColors: [(r: 0.04, g: 0.05, b: 0.15), (r: 0.06, g: 0.27, b: 0.30), (r: 0.02, g: 0.04, b: 0.09)]
    )

    static let silkSunset = BreakScene(
        id: "silkSunset",
        name: "Silk Sunset",
        icon: "sun.horizon.fill",
        gradientColors: [(r: 0.20, g: 0.13, b: 0.27), (r: 0.56, g: 0.29, b: 0.28), (r: 0.64, g: 0.40, b: 0.22)]
    )

    static let forestShafts = BreakScene(
        id: "forestShafts",
        name: "Forest Shafts",
        icon: "leaf.fill",
        gradientColors: [(r: 0.36, g: 0.42, b: 0.26), (r: 0.10, g: 0.20, b: 0.14), (r: 0.03, g: 0.08, b: 0.06)]
    )

    static let starryDrift = BreakScene(
        id: "starryDrift",
        name: "Starry Drift",
        icon: "sparkles",
        gradientColors: [(r: 0.02, g: 0.03, b: 0.08), (r: 0.07, g: 0.06, b: 0.15), (r: 0.03, g: 0.03, b: 0.08)]
    )

    static let rainyGlass = BreakScene(
        id: "rainyGlass",
        name: "Rainy Glass",
        icon: "cloud.rain.fill",
        gradientColors: [(r: 0.04, g: 0.06, b: 0.11), (r: 0.09, g: 0.11, b: 0.17), (r: 0.21, g: 0.15, b: 0.12)]
    )
}
