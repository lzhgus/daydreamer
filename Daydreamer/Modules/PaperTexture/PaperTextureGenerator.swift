import CoreGraphics
import Foundation

/// Renders seamless paper tiles: periodic height field → directional diffuse light → sparse relief marks.
/// Safe to call from any thread.
final class PaperTextureGenerator: @unchecked Sendable {
    static let shared = PaperTextureGenerator()
    static let tileSize = 512

    private let cache = NSCache<NSString, CGImage>() // thread-safe

    func cachedTile(_ preset: PaperTexturePreset, _ appearance: PaperAppearance) -> CGImage? {
        cache.object(forKey: Self.cacheKey(preset, appearance))
    }

    /// Returns the cached tile, or renders it on a background thread.
    func tile(_ preset: PaperTexturePreset, _ appearance: PaperAppearance) async -> CGImage? {
        if let cached = cachedTile(preset, appearance) { return cached }
        // Note: concurrent requests for the same tile may both render it. The result is
        // identical, so this only costs a few ms; track in-flight tasks if that ever matters.
        return await Task.detached(priority: .userInitiated) { [cache] in
            let image = Self.render(preset.recipe, appearance)
            if let image { cache.setObject(image, forKey: Self.cacheKey(preset, appearance)) }
            return image
        }.value
    }

    /// Renders tiles ahead of time so switching to them is immediate.
    func prewarm(_ presets: [PaperTexturePreset], _ appearance: PaperAppearance) {
        Task(priority: .utility) {
            for preset in presets { _ = await tile(preset, appearance) }
        }
    }

    private static func cacheKey(_ preset: PaperTexturePreset, _ appearance: PaperAppearance) -> NSString {
        "\(preset.rawValue).\(appearance.rawValue)" as NSString
    }

    // MARK: - Rendering

    static func render(_ recipe: PaperTextureRecipe, _ appearance: PaperAppearance) -> CGImage? {
        let alpha = reliefAlpha(light: illuminate(recipe), recipe: recipe, appearance: appearance)

        // Warm charcoal grooves on light screens, warm ivory ridges on dark ones.
        let ink: (r: Double, g: Double, b: Double) = appearance == .light ? (58, 46, 36) : (255, 244, 224)
        var pixels = [UInt8](repeating: 0, count: alpha.count * 4)
        for (i, a) in alpha.enumerated() where a > 0 {
            pixels[i * 4] = UInt8(ink.r * a)
            pixels[i * 4 + 1] = UInt8(ink.g * a)
            pixels[i * 4 + 2] = UInt8(ink.b * a)
            pixels[i * 4 + 3] = UInt8(255 * a)
        }

        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: tileSize, height: tileSize,
            bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: tileSize * 4,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )
    }

    /// Lambert shading of the height field by a distant light at the upper left, like `feDiffuseLighting`.
    private static func illuminate(_ recipe: PaperTextureRecipe) -> [Double] {
        let n = tileSize
        var heights = [Double](repeating: 0, count: n * n)
        for y in 0..<n {
            for x in 0..<n { heights[y * n + x] = height(recipe, x: x, y: y) }
        }

        let elevation = 62.0 * .pi / 180
        let azimuth = 225.0 * .pi / 180 // image rows run downwards, so this is the upper left
        let lx = cos(elevation) * cos(azimuth)
        let ly = cos(elevation) * sin(azimuth)
        let lz = sin(elevation)

        var light = [Double](repeating: 0, count: n * n)
        for y in 0..<n {
            let up = (y + n - 1) % n * n
            let down = (y + 1) % n * n
            for x in 0..<n {
                let row = y * n
                let dx = (heights[row + (x + 1) % n] - heights[row + (x + n - 1) % n]) * recipe.relief / 2
                let dy = (heights[down + x] - heights[up + x]) * recipe.relief / 2
                light[row + x] = max(0, (lz - dx * lx - dy * ly) / (dx * dx + dy * dy + 1).squareRoot())
            }
        }
        return light
    }

    /// Turns shading into marks without a gray veil. Overlay windows can't use multiply or screen
    /// blending, so flat areas must be fully transparent: only the strongest deviations from the
    /// median, on the dark side for light screens and the bright side for dark ones, get any alpha.
    private static func reliefAlpha(light: [Double], recipe: PaperTextureRecipe, appearance: PaperAppearance) -> [Double] {
        let sorted = light.sorted()
        func quantile(_ q: Double) -> Double { sorted[Int(q * Double(sorted.count - 1))] }

        let median = quantile(0.5)
        let sign = appearance == .light ? -1.0 : 1.0
        let start = sign * (quantile(appearance == .light ? recipe.coverage : 1 - recipe.coverage) - median)
        let full = sign * (quantile(appearance == .light ? 0.01 : 0.99) - median)
        let range = max(full - start, .ulpOfOne)

        return light.map { value in
            let t = min(1, (sign * (value - median) - start) / range)
            return t > 0 ? recipe.peakAlpha * pow(t, 0.6) : 0
        }
    }

    // MARK: - Height field

    /// Surface height, repeating exactly every `tileSize` pixels in both directions.
    static func height(_ recipe: PaperTextureRecipe, x: Int, y: Int) -> Double {
        var u = Double(x) / Double(tileSize)
        var v = Double(y) / Double(tileSize)
        if recipe.warp > 0 {
            let du = noise(u, v, cellsX: 4, cellsY: 4, seed: recipe.seed &+ 101) - 0.5
            let dv = noise(u, v, cellsX: 4, cellsY: 4, seed: recipe.seed &+ 202) - 0.5
            u += du * recipe.warp
            v += dv * recipe.warp
        }

        var grain = 0.0, amplitude = 1.0, total = 0.0
        for octave in 0..<recipe.octaves {
            grain += amplitude * noise(u, v, cellsX: recipe.cellsX << octave, cellsY: recipe.cellsY << octave, seed: recipe.seed &+ UInt32(octave))
            total += amplitude
            amplitude *= 0.5
        }
        grain /= total

        return grain * (1 - recipe.weaveAmount) + weave(recipe, u, v) * recipe.weaveAmount
    }

    private static func weave(_ recipe: PaperTextureRecipe, _ u: Double, _ v: Double) -> Double {
        let threads = Double(recipe.threads)
        switch recipe.weave {
        case .none:
            return 0
        case .twill:
            let rising = abs(sin(.pi * threads * (u + v)))
            let falling = abs(sin(.pi * threads * (u - v)))
            return max(rising, falling * 0.6) // one direction dominates, as in real twill
        case .linen:
            let a = u * threads, b = v * threads
            let vertical = abs(sin(.pi * a)), horizontal = abs(sin(.pi * b))
            let verticalOnTop = (Int(floor(a)) + Int(floor(b))) & 1 == 0
            return verticalOnTop ? max(vertical, horizontal * 0.5) : max(horizontal, vertical * 0.5)
        }
    }

    /// Value noise in 0...1 on a lattice that wraps around at the tile edge.
    private static func noise(_ u: Double, _ v: Double, cellsX: Int, cellsY: Int, seed: UInt32) -> Double {
        let px = u * Double(cellsX), py = v * Double(cellsY)
        let x0 = Int(floor(px)), y0 = Int(floor(py))
        let fx = px - Double(x0), fy = py - Double(y0)
        let sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy)

        func lattice(_ ix: Int, _ iy: Int) -> Double {
            hash(UInt32(wrap(ix, cellsX)), UInt32(wrap(iy, cellsY)), seed)
        }
        let top = lattice(x0, y0) * (1 - sx) + lattice(x0 + 1, y0) * sx
        let bottom = lattice(x0, y0 + 1) * (1 - sx) + lattice(x0 + 1, y0 + 1) * sx
        return top * (1 - sy) + bottom * sy
    }

    private static func wrap(_ i: Int, _ period: Int) -> Int {
        let r = i % period
        return r < 0 ? r + period : r
    }

    private static func hash(_ x: UInt32, _ y: UInt32, _ seed: UInt32) -> Double {
        var h = x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 2_246_822_519
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Double(h) / Double(UInt32.max)
    }
}
