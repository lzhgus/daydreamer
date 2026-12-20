import Foundation
import Defaults

enum PaperAppearance: String, CaseIterable {
    case light
    case dark
}

enum PaperTexturePreset: String, Codable, CaseIterable, Identifiable, Defaults.Serializable, Defaults.PreferRawRepresentable {
    case classicMatte
    case whisperWeave
    case saddleLinen
    case paintersPress
    case vellumMist
    case sunbakedParchment

    var id: String { rawValue }

    var name: String {
        switch self {
        case .classicMatte: return L10n.string("Classic Matte")
        case .whisperWeave: return L10n.string("Whisper Weave")
        case .saddleLinen: return L10n.string("Saddle Linen")
        case .paintersPress: return L10n.string("Painter's Press")
        case .vellumMist: return L10n.string("Vellum Mist")
        case .sunbakedParchment: return L10n.string("Sunbaked Parchment")
        }
    }

    var subtitle: String {
        switch self {
        case .classicMatte: return L10n.string("Fine cotton matte")
        case .whisperWeave: return L10n.string("Ultra-fine diagonal twill")
        case .saddleLinen: return L10n.string("Crossed linen threads")
        case .paintersPress: return L10n.string("Cold-press watercolor tooth")
        case .vellumMist: return L10n.string("Soft vellum grain")
        case .sunbakedParchment: return L10n.string("Warm parchment fibers")
        }
    }

    /// Layer opacity used until the user picks their own strength.
    func defaultIntensity(for appearance: PaperAppearance) -> Double {
        let (light, dark): (Double, Double)
        switch self {
        case .classicMatte: (light, dark) = (0.40, 0.30)
        case .whisperWeave: (light, dark) = (0.35, 0.25)
        case .saddleLinen: (light, dark) = (0.35, 0.25)
        case .paintersPress: (light, dark) = (0.40, 0.30)
        case .vellumMist: (light, dark) = (0.45, 0.35)
        case .sunbakedParchment: (light, dark) = (0.40, 0.30)
        }
        return appearance == .light ? light : dark
    }

    var recipe: PaperTextureRecipe {
        switch self {
        case .classicMatte:
            return PaperTextureRecipe(seed: 11, cellsX: 144, cellsY: 144, octaves: 2, relief: 1.6, coverage: 0.13, peakAlpha: 0.70)
        case .whisperWeave:
            return PaperTextureRecipe(seed: 23, cellsX: 64, cellsY: 64, octaves: 2, weave: .twill, threads: 64, weaveAmount: 0.75, relief: 1.6, coverage: 0.13, peakAlpha: 0.65)
        case .saddleLinen:
            return PaperTextureRecipe(seed: 37, cellsX: 48, cellsY: 48, octaves: 3, weave: .linen, threads: 64, weaveAmount: 0.6, relief: 1.8, coverage: 0.14, peakAlpha: 0.70)
        case .paintersPress:
            return PaperTextureRecipe(seed: 41, cellsX: 40, cellsY: 40, octaves: 4, relief: 4.0, coverage: 0.14, peakAlpha: 0.75)
        case .vellumMist:
            return PaperTextureRecipe(seed: 53, cellsX: 224, cellsY: 224, octaves: 1, relief: 1.8, coverage: 0.13, peakAlpha: 0.65)
        case .sunbakedParchment:
            return PaperTextureRecipe(seed: 67, cellsX: 20, cellsY: 112, octaves: 3, warp: 0.03, relief: 2.4, coverage: 0.13, peakAlpha: 0.75)
        }
    }
}

/// Fixed rendering parameters of a preset. All frequencies are whole numbers per tile, which is what
/// makes the tile seamless.
struct PaperTextureRecipe {
    enum Weave {
        case none
        /// Threads running at ±45°.
        case twill
        /// Horizontal and vertical threads passing over and under each other.
        case linen
    }

    var seed: UInt32
    /// Noise lattice cells per tile in the first octave. Different values stretch the grain into fibers.
    var cellsX: Int
    var cellsY: Int
    var octaves: Int
    var weave: Weave = .none
    /// Threads per tile. Must be even so the over/under pattern closes at the tile edge.
    var threads = 0
    /// Share of the height field that comes from the weave rather than the noise.
    var weaveAmount: Double = 0
    /// How far low-frequency noise bends the grain, as a fraction of the tile.
    var warp: Double = 0
    /// Height scale used for lighting, in pixels.
    var relief: Double
    /// Fraction of pixels that receive any ink. The rest are fully transparent.
    var coverage: Double
    var peakAlpha: Double
}
