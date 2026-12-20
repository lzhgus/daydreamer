import Foundation
import Defaults

enum DeskLampPosition: String, Codable, CaseIterable {
    case top
    case topLeft
    case topRight
    case left
    case right

    var name: String {
        switch self {
        case .top: return L10n.string("Top")
        case .topLeft: return L10n.string("Top left")
        case .topRight: return L10n.string("Top right")
        case .left: return L10n.string("Left")
        case .right: return L10n.string("Right")
        }
    }

    /// Where the bulb sits, in unit layer coordinates (origin at the bottom left).
    var anchor: CGPoint {
        switch self {
        case .top: return CGPoint(x: 0.5, y: 1)
        case .topLeft: return CGPoint(x: 0, y: 1)
        case .topRight: return CGPoint(x: 1, y: 1)
        case .left: return CGPoint(x: 0, y: 0.5)
        case .right: return CGPoint(x: 1, y: 0.5)
        }
    }
}

struct DeskLampConfig: Codable, Equatable, Defaults.Serializable {
    var position: DeskLampPosition
    /// All three are 0...1.
    var warmth: Double
    var spread: Double
    var intensity: Double

    /// sRGB light color, from soft cream (0) to deep amber (1).
    var rgb: (red: Double, green: Double, blue: Double) {
        ((250 - 35 * warmth) / 255, (210 - 100 * warmth) / 255, (160 - 140 * warmth) / 255)
    }

    /// Half-axes of the light ellipse, as fractions of the screen.
    var radius: CGSize {
        CGSize(width: 0.35 + 0.75 * spread, height: 0.45 + 0.85 * spread)
    }

    /// Stops for core, falloff and edge. A wider lamp also falls off more gently.
    var locations: [Double] { [0, 0.3 + 0.25 * spread, 1] }

    /// Alpha at each stop. The core stays translucent so text remains readable at full intensity.
    static let stopAlphas = [0.5, 0.2, 0]
}

enum DeskLampPreset: String, CaseIterable, Identifiable {
    case quietAurora
    case goldenHour
    case softCandlelight
    case midnightOil
    case nookLantern
    case gallerySpot

    var id: String { rawValue }

    var name: String {
        switch self {
        case .quietAurora: return L10n.string("Quiet Aurora")
        case .goldenHour: return L10n.string("Golden Hour")
        case .softCandlelight: return L10n.string("Soft Candlelight")
        case .midnightOil: return L10n.string("Midnight Oil")
        case .nookLantern: return L10n.string("Nook Lantern")
        case .gallerySpot: return L10n.string("Gallery Spot")
        }
    }

    var config: DeskLampConfig {
        switch self {
        case .quietAurora: return DeskLampConfig(position: .top, warmth: 0.35, spread: 0.75, intensity: 0.35)
        case .goldenHour: return DeskLampConfig(position: .topRight, warmth: 0.60, spread: 0.85, intensity: 0.45)
        case .softCandlelight: return DeskLampConfig(position: .left, warmth: 0.80, spread: 0.45, intensity: 0.40)
        case .midnightOil: return DeskLampConfig(position: .topLeft, warmth: 0.95, spread: 0.55, intensity: 0.50)
        case .nookLantern: return DeskLampConfig(position: .right, warmth: 0.70, spread: 0.35, intensity: 0.45)
        case .gallerySpot: return DeskLampConfig(position: .top, warmth: 0.15, spread: 0.25, intensity: 0.40)
        }
    }

    /// The preset a config matches exactly, or nil once the user has adjusted it.
    static func matching(_ config: DeskLampConfig) -> DeskLampPreset? {
        allCases.first { $0.config == config }
    }
}
