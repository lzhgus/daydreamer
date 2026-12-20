import XCTest
import AppKit
@testable import Daydreamer

final class PaperTextureTests: XCTestCase {
    // MARK: - Tiles

    /// Alpha channel of a rendered tile, row by row.
    private func alpha(of image: CGImage) throws -> [Double] {
        let data = try XCTUnwrap(image.dataProvider?.data) as Data
        return stride(from: 3, to: data.count, by: 4).map { Double(data[$0]) / 255 }
    }

    func test_tiles_areValidSparseAndSeamless() throws {
        let n = PaperTextureGenerator.tileSize
        for preset in PaperTexturePreset.allCases {
            for appearance in PaperAppearance.allCases {
                let label = "\(preset) \(appearance)"
                let image = try XCTUnwrap(PaperTextureGenerator.render(preset.recipe, appearance), label)
                XCTAssertEqual(image.width, n, label)
                XCTAssertEqual(image.height, n, label)
                let alpha = try alpha(of: image)

                // No gray veil: flat areas are clear, and what remains is strong enough to feel.
                let mean = alpha.reduce(0, +) / Double(alpha.count)
                XCTAssertTrue((0.04...0.14).contains(mean), "\(label): mean alpha \(mean)")
                let clear = Double(alpha.filter { $0 == 0 }.count) / Double(alpha.count)
                XCTAssertTrue((0.85...0.90).contains(clear), "\(label): clear fraction \(clear)")
                XCTAssertGreaterThan(alpha.sorted()[alpha.count * 99 / 100], 0.5, label)

                // The step across the tile edge is no bigger than steps between neighbours inside it.
                func columnStep(_ a: Int, _ b: Int) -> Double {
                    (0..<n).reduce(0) { $0 + abs(alpha[$1 * n + a] - alpha[$1 * n + b]) } / Double(n)
                }
                func rowStep(_ a: Int, _ b: Int) -> Double {
                    (0..<n).reduce(0) { $0 + abs(alpha[a * n + $1] - alpha[b * n + $1]) } / Double(n)
                }
                let columnMax = (0..<n - 1).map { columnStep($0, $0 + 1) }.max()!
                let rowMax = (0..<n - 1).map { rowStep($0, $0 + 1) }.max()!
                XCTAssertLessThanOrEqual(columnStep(n - 1, 0), columnMax, "\(label): left/right seam")
                XCTAssertLessThanOrEqual(rowStep(n - 1, 0), rowMax, "\(label): top/bottom seam")
            }
        }
    }

    /// Fine grain can hide a seam from the pixel check above, so also check the surface itself repeats.
    func test_heightField_repeatsEveryTile() {
        let n = PaperTextureGenerator.tileSize
        for preset in PaperTexturePreset.allCases {
            for i in stride(from: 0, to: n, by: 7) {
                let j = (i * 31) % n
                let height = PaperTextureGenerator.height(preset.recipe, x: i, y: j)
                XCTAssertEqual(height, PaperTextureGenerator.height(preset.recipe, x: i + n, y: j), accuracy: 1e-6, "\(preset)")
                XCTAssertEqual(height, PaperTextureGenerator.height(preset.recipe, x: i, y: j + n), accuracy: 1e-6, "\(preset)")
            }
        }
    }

    func test_tile_isCachedPerPresetAndAppearance() async {
        let generator = PaperTextureGenerator()
        XCTAssertNil(generator.cachedTile(.classicMatte, .light))
        let tile = await generator.tile(.classicMatte, .light)
        XCTAssertNotNil(tile)
        XCTAssertTrue(generator.cachedTile(.classicMatte, .light) === tile)
        XCTAssertNil(generator.cachedTile(.classicMatte, .dark))
    }

    // MARK: - Desk lamp

    func test_lamp_warmthMapsToColor() {
        func rgb(_ warmth: Double) -> [Double] {
            let color = DeskLampConfig(position: .top, warmth: warmth, spread: 0.5, intensity: 0.5).rgb
            return [color.red * 255, color.green * 255, color.blue * 255]
        }
        for (warmth, expected) in [(0.0, [250.0, 210, 160]), (0.5, [232.5, 160, 90]), (1, [215, 110, 20])] {
            for (actual, value) in zip(rgb(warmth), expected) { XCTAssertEqual(actual, value, accuracy: 0.001) }
        }
    }

    func test_lampPresets_areValidAndDistinct() {
        XCTAssertEqual(DeskLampPreset.allCases.count, 6)
        for preset in DeskLampPreset.allCases {
            let config = preset.config
            for value in [config.warmth, config.spread, config.intensity] {
                XCTAssertTrue((0...1).contains(value), "\(preset)")
            }
            XCTAssertEqual(config.locations, config.locations.sorted(), "\(preset)")
            XCTAssertEqual(DeskLampPreset.matching(config), preset, "Two presets share a config")
        }
        var custom = DeskLampPreset.quietAurora.config
        custom.warmth += 0.01
        XCTAssertNil(DeskLampPreset.matching(custom))
    }

    // MARK: - Theme

    private func scheduled(_ hour: Int, light: Int, dark: Int) -> PaperAppearance {
        PaperController.appearance(mode: .schedule, systemIsDark: false, hour: hour, lightStart: light, darkStart: dark)
    }

    func test_schedule_daytime() {
        XCTAssertEqual(scheduled(5, light: 6, dark: 18), .dark)
        XCTAssertEqual(scheduled(6, light: 6, dark: 18), .light)
        XCTAssertEqual(scheduled(17, light: 6, dark: 18), .light)
        XCTAssertEqual(scheduled(18, light: 6, dark: 18), .dark)
        XCTAssertEqual(scheduled(0, light: 6, dark: 18), .dark)
    }

    func test_schedule_lightPeriodAcrossMidnight() {
        XCTAssertEqual(scheduled(19, light: 20, dark: 4), .dark)
        XCTAssertEqual(scheduled(20, light: 20, dark: 4), .light)
        XCTAssertEqual(scheduled(0, light: 20, dark: 4), .light)
        XCTAssertEqual(scheduled(3, light: 20, dark: 4), .light)
        XCTAssertEqual(scheduled(4, light: 20, dark: 4), .dark)
    }

    func test_themeMode_systemAndFixed() {
        func resolve(_ mode: PaperThemeMode, dark: Bool) -> PaperAppearance {
            PaperController.appearance(mode: mode, systemIsDark: dark, hour: 12, lightStart: 6, darkStart: 18)
        }
        XCTAssertEqual(resolve(.system, dark: true), .dark)
        XCTAssertEqual(resolve(.system, dark: false), .light)
        XCTAssertEqual(resolve(.light, dark: true), .light)
        XCTAssertEqual(resolve(.dark, dark: false), .dark)
    }

    // MARK: - Apps and pins

    func test_appFilter() {
        func allowed(_ id: String?, _ mode: PaperAppFilterMode) -> Bool {
            PaperController.isAllowed(id, mode: mode, excluded: ["store"], included: ["editor"])
        }
        XCTAssertFalse(allowed("store", .exclude))
        XCTAssertTrue(allowed("editor", .exclude))
        XCTAssertTrue(allowed(nil, .exclude))
        XCTAssertTrue(allowed("editor", .include))
        XCTAssertFalse(allowed("store", .include))
        XCTAssertFalse(allowed(nil, .include))
    }

    func test_nextPreset_cyclesPins() {
        let pinned: [PaperTexturePreset] = [.saddleLinen, .vellumMist, .classicMatte]
        XCTAssertEqual(PaperController.nextPreset(after: .saddleLinen, pinned: pinned), .vellumMist)
        XCTAssertEqual(PaperController.nextPreset(after: .classicMatte, pinned: pinned), .saddleLinen, "Wraps around")
        XCTAssertEqual(PaperController.nextPreset(after: .paintersPress, pinned: pinned), .saddleLinen, "Current isn't pinned")
        XCTAssertEqual(PaperController.nextPreset(after: .classicMatte, pinned: []), .whisperWeave, "Nothing pinned: all presets")
    }

    // MARK: - Overlay window

    func test_coveredFrame_leavesMenuBarUncovered() {
        func covered(visibleHeight: CGFloat, safeTop: CGFloat, clean: Bool = true) -> NSRect {
            PaperOverlayWindow.coveredFrame(
                screenFrame: NSRect(x: 100, y: 50, width: 1000, height: 800),
                visibleFrame: NSRect(x: 100, y: 50, width: 1000, height: visibleHeight),
                safeAreaTop: safeTop, keepMenuBarClean: clean
            )
        }
        XCTAssertEqual(covered(visibleHeight: 776, safeTop: 0), NSRect(x: 100, y: 50, width: 1000, height: 776), "External display")
        XCTAssertEqual(covered(visibleHeight: 800, safeTop: 38).height, 762, "Notch with auto-hidden menu bar")
        XCTAssertEqual(covered(visibleHeight: 800, safeTop: 0).height, 800, "Auto-hidden menu bar")
        XCTAssertEqual(covered(visibleHeight: 776, safeTop: 38, clean: false).height, 800)
    }

    @MainActor
    func test_window_neverInterceptsInputAndObeysScreenshotSetting() throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let window = PaperOverlayWindow(for: screen, keepMenuBarClean: true, hideInScreenshots: true)
        XCTAssertTrue(window.ignoresMouseEvents)
        XCTAssertFalse(window.canBecomeKey)
        XCTAssertFalse(window.hidesOnDeactivate)
        XCTAssertEqual(window.level, .screenSaver)
        XCTAssertEqual(window.sharingType, .none)
        let shared = PaperOverlayWindow(for: screen, keepMenuBarClean: true, hideInScreenshots: false)
        XCTAssertEqual(shared.sharingType, .readOnly)
    }

    @MainActor
    func test_window_isOrderedOutAfterFadeUnlessShownAgain() throws {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        let window = PaperOverlayWindow(for: screen, keepMenuBarClean: true, hideInScreenshots: true)
        window.setVisible(true, duration: 0)
        XCTAssertTrue(window.isVisible)

        window.setVisible(false, duration: 0.05)
        window.setVisible(true, duration: 0.05)
        RunLoop.main.run(until: Date() + 0.3)
        XCTAssertTrue(window.isVisible, "A cancelled fade-out must not hide the window")
        XCTAssertEqual(window.alphaValue, 1)

        window.setVisible(false, duration: 0.05)
        let hidden = expectation(for: NSPredicate { _, _ in !window.isVisible }, evaluatedWith: nil)
        wait(for: [hidden], timeout: 2)
    }
}
