import AppKit
import Defaults
import XCTest
@testable import Daydreamer

@MainActor
final class PaperPreviewTests: XCTestCase {
    private var arguments: [String: Any] = [:]
    private var controller: PaperController!
    private let lamp = DeskLampPreset.midnightOil.config

    override func setUp() async throws {
        arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        use(paper: false, lamp: false)
        controller = PaperController()
    }

    override func tearDown() async throws {
        controller.setPreview(nil)
        controller = nil
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    /// Set like launch arguments, which win over the stored settings without overwriting them.
    private func use(paper: Bool, lamp: Bool) {
        let settings: [String: Any] = [
            "paperEnabled": paper, "deskLampEnabled": lamp, "deskLampDarkModeOnly": false,
            "paperThemeMode": "light", "paperLightPreset": "classicMatte", "paperAppFilterMode": "exclude",
        ]
        UserDefaults.standard.setVolatileDomain(arguments.merging(settings) { $1 }, forName: UserDefaults.argumentDomain)
    }

    /// Everything stored about paper and lamp.
    private func stored() -> NSDictionary {
        let all = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier!) ?? [:]
        return all.filter { $0.key.hasPrefix("paper") || $0.key.hasPrefix("deskLamp") } as NSDictionary
    }

    // MARK: - Preview

    func test_preview_worksWhileEverythingIsOff_andLeavesNothingBehind() {
        let before = stored()
        XCTAssertTrue(controller.plan.isEmpty)

        controller.setPreview(.texture(.saddleLinen, .dark))
        XCTAssertEqual(controller.previewOverride, .texture(.saddleLinen, .dark))
        XCTAssertEqual(controller.plan.texture?.preset, .saddleLinen)
        XCTAssertEqual(controller.plan.texture?.appearance, .dark)
        XCTAssertNil(controller.plan.lamp)

        controller.setPreview(.lamp(lamp))
        XCTAssertNil(controller.plan.texture)
        XCTAssertEqual(controller.plan.lamp, lamp)

        XCTAssertFalse(Defaults[.paperEnabled])
        XCTAssertFalse(Defaults[.deskLampEnabled])
        controller.setPreview(nil)
        XCTAssertNil(controller.previewOverride)
        XCTAssertTrue(controller.plan.isEmpty)
        XCTAssertEqual(stored(), before)
    }

    func test_preview_replacesOnlyItsOwnHalf_andGoesBackToTheSettings() {
        use(paper: true, lamp: true)
        let settings = controller.plan
        XCTAssertEqual(settings.texture?.preset, .classicMatte)
        XCTAssertNotNil(settings.lamp)

        controller.setPreview(.texture(.vellumMist, .light))
        XCTAssertEqual(controller.plan.texture?.preset, .vellumMist)
        XCTAssertEqual(controller.plan.lamp, settings.lamp)
        controller.setPreview(.lamp(lamp))
        XCTAssertEqual(controller.plan.texture, settings.texture)
        XCTAssertEqual(controller.plan.lamp, lamp)
        controller.setPreview(nil)
        XCTAssertEqual(controller.plan, settings)
    }

    func test_preview_usesTheStrengthOfThePreviewedTexture() {
        let plan = PaperPlan().previewing(.texture(.vellumMist, .dark)) { preset, appearance in
            preset == .vellumMist && appearance == .dark ? 0.7 : 0
        }
        XCTAssertEqual(plan, PaperPlan(texture: .init(preset: .vellumMist, appearance: .dark, opacity: 0.7)))
        XCTAssertEqual(plan.previewing(nil) { _, _ in 0 }, plan)
    }

    // MARK: - Hover

    private func waitForPreview(_ expected: PaperPreviewOverride?) async throws {
        for _ in 0..<200 where controller.previewOverride != expected { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(controller.previewOverride, expected)
    }

    func test_hover_waitsForThePointerToRest() async throws {
        controller.hover(.lamp(lamp), isHovering: true)
        XCTAssertNil(controller.previewOverride)
        try await waitForPreview(.lamp(lamp))
        controller.hover(.lamp(lamp), isHovering: false)
        XCTAssertNotNil(controller.previewOverride, "No flicker on the way to the next card")
        try await waitForPreview(nil)
    }

    func test_hover_followsTheNewCard_evenIfTheOldOneReportsLate() async throws {
        controller.hover(.lamp(lamp), isHovering: true)
        controller.hover(.texture(.saddleLinen, .light), isHovering: true)
        controller.hover(.lamp(lamp), isHovering: false)
        try await waitForPreview(.texture(.saddleLinen, .light))
    }

    func test_clearing_alsoCancelsAWaitingHover() async throws {
        controller.hover(.lamp(lamp), isHovering: true)
        controller.setPreview(nil)
        try await Task.sleep(for: .milliseconds(250))
        XCTAssertNil(controller.previewOverride)
    }

    // MARK: - Overlay window

    private func makeWindow() throws -> PaperOverlayWindow {
        let screen = try XCTUnwrap(NSScreen.screens.first)
        return PaperOverlayWindow(for: screen, keepMenuBarClean: false, hideInScreenshots: true)
    }

    private func content(_ preset: PaperTexturePreset) -> PaperOverlayContent {
        PaperOverlayContent(tile: PaperTextureGenerator.render(preset.recipe, .light), tileOpacity: 0.4)
    }

    func test_window_coversItsScreenWithLocalBounds() throws {
        for screen in NSScreen.screens {
            let window = PaperOverlayWindow(for: screen, keepMenuBarClean: false, hideInScreenshots: true)
            XCTAssertEqual(window.frame, screen.frame)
            XCTAssertEqual(window.contentView?.frame, NSRect(origin: .zero, size: screen.frame.size))
            for layer in window.contentView?.layer?.sublayers ?? [] {
                XCTAssertEqual(layer.frame, NSRect(origin: .zero, size: screen.frame.size))
            }
        }
    }

    func test_textureChange() {
        func change(visible: Bool = true, duration: TimeInterval = 0.2, reduceMotion: Bool = false) -> PaperOverlayWindow.TextureChange {
            PaperOverlayWindow.textureChange(isPaperVisible: visible, duration: duration, reduceMotion: reduceMotion)
        }
        XCTAssertEqual(change(), .wipe)
        XCTAssertEqual(change(reduceMotion: true), .crossfade)
        XCTAssertEqual(change(visible: false), .immediate)
        XCTAssertEqual(change(duration: 0), .immediate)
    }

    func test_wipe_removesItsMaskWhenDone() throws {
        let window = try makeWindow()
        window.apply(content(.classicMatte), duration: 0.2, reduceMotion: false)
        XCTAssertFalse(window.isRevealingPaper, "Nothing to replace yet")
        window.apply(content(.saddleLinen), duration: 0.2, reduceMotion: false)
        window.apply(content(.vellumMist), duration: 0.2, reduceMotion: false)
        XCTAssertTrue(window.isRevealingPaper)
        wait(for: [expectation(for: NSPredicate { _, _ in !window.isRevealingPaper }, evaluatedWith: nil)], timeout: 5)
    }

    func test_reduceMotion_neverMasksThePaper() throws {
        let window = try makeWindow()
        window.apply(content(.classicMatte), duration: 0.2, reduceMotion: true)
        window.apply(content(.saddleLinen), duration: 0.2, reduceMotion: true)
        XCTAssertFalse(window.isRevealingPaper)
    }

    private func lampLayer(of window: PaperOverlayWindow) throws -> CAGradientLayer {
        try XCTUnwrap(window.contentView?.layer?.sublayers?.compactMap { $0 as? CAGradientLayer }.first)
    }

    func test_lamp_bloomsOnlyWhenSwitchedOn() throws {
        let window = try makeWindow()
        let layer = try lampLayer(of: window)
        window.apply(PaperOverlayContent(tileOpacity: 0, lamp: lamp), duration: 0.2, reduceMotion: false)
        let bloom = try XCTUnwrap(layer.animation(forKey: "endPoint") as? CABasicAnimation)
        XCTAssertEqual(bloom.duration, PaperOverlayWindow.bloomDuration)
        XCTAssertEqual((bloom.fromValue as? NSValue)?.pointValue, PaperOverlayWindow.lampEdge(lamp, scale: PaperOverlayWindow.bloomStart))
        XCTAssertEqual(layer.endPoint, PaperOverlayWindow.lampEdge(lamp))
        XCTAssertEqual(Double(layer.opacity), lamp.intensity, accuracy: 0.001)

        window.apply(PaperOverlayContent(tileOpacity: 0, lamp: nil), duration: 0.2, reduceMotion: false)
        XCTAssertEqual(layer.opacity, 0)
        XCTAssertEqual(layer.endPoint, PaperOverlayWindow.lampEdge(lamp, scale: PaperOverlayWindow.bloomStart), "Gathers back into the bulb")
    }

    func test_lamp_onlyFadesWithReduceMotion() throws {
        let window = try makeWindow()
        let layer = try lampLayer(of: window)
        window.apply(PaperOverlayContent(tileOpacity: 0, lamp: lamp), duration: 0.2, reduceMotion: true)
        XCTAssertNil(layer.animation(forKey: "endPoint"))
        XCTAssertNotNil(layer.animation(forKey: "opacity"))
        window.apply(PaperOverlayContent(tileOpacity: 0, lamp: nil), duration: 0.2, reduceMotion: true)
        XCTAssertNil(layer.animation(forKey: "endPoint"))
        XCTAssertEqual(layer.endPoint, PaperOverlayWindow.lampEdge(lamp))
        XCTAssertEqual(layer.opacity, 0)
    }
}
